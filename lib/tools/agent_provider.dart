import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../features/chat/backend_service.dart';
import '../../features/chat/chat_service.dart';
import '../../features/settings/settings_provider.dart';
import '../../models/server_profile.dart';
import '../../services/attachment/claude_message_builder.dart';
import '../../services/attachment/deepseek_message_builder.dart';
import '../../services/attachment/gemini_message_builder.dart';
import '../../services/attachment/gigachat_message_builder.dart';
import '../../services/attachment/message_builder.dart';
import '../../services/attachment/openai_message_builder.dart';
import '../../ssh/ssh_client_service.dart';
import '../../ssh/ssh_errors.dart';
import 'agent_event.dart';
import 'hitl_manager.dart';
import 'tool.dart';
import 'tool_executor.dart';
import 'trajectory_logger.dart';

/// Результат выполнения одного tool call
class ToolCallResult {
  final String toolCallId;
  final String toolName;
  final Map<String, dynamic> arguments;
  final String output;
  final String? error;
  final int? exitCode;
  final bool success;

  const ToolCallResult({
    required this.toolCallId,
    required this.toolName,
    required this.arguments,
    required this.output,
    this.error,
    this.exitCode,
    required this.success,
  });

  String get displayOutput => output.length > 200 ? '${output.substring(0, 200)}...' : output;

  @override
  String toString() => 'ToolCallResult(tool=$toolName, id=$toolCallId, success=$success, output=${output.length} chars)';
}

/// Результат работы агента
class AgentResult {
  final String finalAnswer;
  final List<ToolCallResult> toolCallResults;
  final int iterations;
  final Duration duration;
  final bool reachedMaxIterations;

  const AgentResult({
    required this.finalAnswer,
    required this.toolCallResults,
    required this.iterations,
    required this.duration,
    this.reachedMaxIterations = false,
  });

  @override
  String toString() =>
      'AgentResult(iterations=$iterations, duration=${duration.inMilliseconds}ms, answer=${finalAnswer.length} chars, toolCalls=${toolCallResults.length})';
}

/// Agent loop — headless-совместимый агентный цикл (Фаза 4a).
///
/// Реализует function-calling:
/// 1. LLM получает вопрос + описание tools
/// 2. LLM решает вызвать tool или вернуть ответ
/// 3. Tool calls выполняются через ToolExecutor (с HITL для опасных)
/// 4. Результаты возвращаются в LLM
/// 5. Цикл повторяется до финального ответа или лимита итераций
class AgentProvider {
  final ChatService _chatService;
  final SshClientService _sshService;
  final BackendService? _backendService;
  final Settings _settings;
  final TrajectoryLogger _trajectoryLogger;
  final HitlConfirmCallback? _hitlCallback;
  final int maxIterations;

  AgentProvider({
    required ChatService chatService,
    required SshClientService sshService,
    BackendService? backendService,
    required Settings settings,
    TrajectoryLogger? trajectoryLogger,
    HitlConfirmCallback? hitlCallback,
    this.maxIterations = 5,
  })  : _chatService = chatService,
        _sshService = sshService,
        _backendService = backendService,
        _settings = settings,
        _trajectoryLogger = trajectoryLogger ?? TrajectoryLogger(),
        _hitlCallback = hitlCallback;

  /// Главная точка входа: обработать вопрос пользователя (headless-путь).
  ///
  /// Возвращает [AgentResult] с финальным ответом и историей tool calls.
  /// Без отправки событий в UI — для headless-тестов и бэкенда.
  Future<AgentResult> processQuestion(String question, {String? domain}) async {
    return _processQuestionInternal(
      question,
      onEvent: null,
      profile: null,
      sshServiceOverride: null,
      domain: domain,
    );
  }

  /// Обработать вопрос с отправкой событий в UI и SSH через профиль сервера.
  ///
  /// [profile] — сервер, к которому привязан чат.
  /// [sshService] — SSH-сервис (если null — создастся свой).
  /// [onEvent] — колбэк для промежуточных событий (tool call, результат, HITL и т.д.).
  /// [privateKeyPem] — PEM-ключ для SSH (если null — будет запрошен из keyStorage).
  /// [onUnknownHostKey] — колбэк для верификации хостового ключа.
  /// [onHostKeyMismatch] — колбэк при несовпадении хостового ключа.
  /// [attachmentId] — идентификатор загруженного файла (если есть).
  /// [mimeType] — MIME-тип attachment.
  ///
  /// Возвращает [AgentResult]. События отправляются в [onEvent].
  Future<AgentResult> processQuestionWithServer({
    required String question,
    required ServerProfile profile,
    required SshClientService sshService,
    ValueChanged<AgentEvent>? onEvent,
    String? privateKeyPem,
    Future<bool> Function(String fingerprintSha256)? onUnknownHostKey,
    Future<bool> Function(String savedFingerprint, String newFingerprint)? onHostKeyMismatch,
    String? domain,
    String? attachmentId,
    String? mimeType,
  }) async {
    return _processQuestionInternal(
      question,
      onEvent: onEvent,
      profile: profile,
      sshServiceOverride: sshService,
      privateKeyPem: privateKeyPem,
      onUnknownHostKey: onUnknownHostKey,
      onHostKeyMismatch: onHostKeyMismatch,
      domain: domain,
      attachmentId: attachmentId,
      mimeType: mimeType,
    );
  }

  /// Внутренняя реализация agent loop с опциональными событиями и SSH.
  Future<AgentResult> _processQuestionInternal(
    String question, {
    ValueChanged<AgentEvent>? onEvent,
    ServerProfile? profile,
    SshClientService? sshServiceOverride,
    String? privateKeyPem,
    Future<bool> Function(String fingerprintSha256)? onUnknownHostKey,
    Future<bool> Function(String savedFingerprint, String newFingerprint)? onHostKeyMismatch,
    String? domain,
    String? attachmentId,
    String? mimeType,
  }) async {
    final stopwatch = Stopwatch()..start();
    final domainValue = domain ?? _settings.domain;

    // Формируем системный промпт
    final systemPrompt = _buildSystemPrompt();

    // История сообщений: system + user
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
    ];

    // Используем MessageBuilder для формирования user message с attachment
    final providerId = _settings.provider.id;
    final userMessage = _buildUserMessageWithAttachment(
      question, attachmentId, mimeType, providerId,
    );
    messages.add(userMessage);

    final toolCallResults = <ToolCallResult>[];
    int iteration = 0;
    bool sshConnected = false;

    // Если есть SSH-сервис — подключаемся при первом tool call
    SshClientService? effectiveSshService;
    if (profile != null && sshServiceOverride != null) {
      effectiveSshService = sshServiceOverride;
    }

    while (iteration < maxIterations) {
      iteration++;

      debugPrint('\n========== ITERATION $iteration / $maxIterations ==========');
      debugPrint('[Agent] Messages in history: ${messages.length}');

      // Формируем tools для function-calling
      final tools = _buildTools();

      // Вызываем LLM
      ChatApiResponse response;
      try {
        response = await _chatService.sendMessage(
          messages: messages,
          apiKey: _settings.apiKey,
          model: _settings.model.isEmpty ? 'gpt-4o' : _settings.model,
          baseUrl: _settings.baseUrl,
          provider: _settings.provider,
          tools: tools,
        );
      } catch (e) {
        debugPrint('[Agent] LLM call failed: $e');
        if (onEvent != null) {
          onEvent(ErrorEvent(message: 'Ошибка вызова LLM: $e'));
        }
        return AgentResult(
          finalAnswer: 'Ошибка вызова LLM: $e',
          toolCallResults: toolCallResults,
          iterations: iteration,
          duration: stopwatch.elapsed,
        );
      }

      // Проверяем: tool_calls или финальный ответ?
      debugPrint('[Agent] hasToolCalls: ${response.hasToolCalls}');
      debugPrint('[Agent] answer: ${response.answer.substring(0, response.answer.length > 100 ? 100 : response.answer.length)}');
      if (response.hasToolCalls) {
        debugPrint('[Agent] tool_calls count: ${response.toolCalls.length}');
        for (final tc in response.toolCalls) {
          debugPrint('[Agent]   tool_call: id=${tc.id}, name=${tc.name}, args=$tc.arguments');
        }
      }

      if (response.hasToolCalls) {
        // Выполняем tool calls
        for (final toolCall in response.toolCalls) {
          debugPrint('  [Agent] Tool call: ${toolCall.name}(${toolCall.arguments})');

          // Отправляем событие вызова tool
          if (onEvent != null) {
            onEvent(ToolCallEvent(
              toolName: toolCall.name,
              arguments: toolCall.arguments,
            ));
          }

          // Подключаем SSH при первом tool call если нужно
          if (effectiveSshService != null && !sshConnected) {
            try {
              await effectiveSshService.connect(
                profile!,
                privateKeyPem!,
                onUnknownHostKey: onUnknownHostKey!,
                onHostKeyMismatch: onHostKeyMismatch,
              );
              sshConnected = true;
            } on SshConnectionException catch (e) {
              if (onEvent != null) {
                onEvent(ErrorEvent(message: e.rawMessage ?? 'SSH connection failed'));
              }
              // Не продолжаем цикл при ошибке подключения
              return AgentResult(
                finalAnswer: 'Ошибка подключения SSH: ${e.rawMessage}',
                toolCallResults: toolCallResults,
                iterations: iteration,
                duration: stopwatch.elapsed,
              );
            } on Exception catch (e) {
              if (onEvent != null) {
                onEvent(ErrorEvent(message: 'SSH connection failed: $e'));
              }
              return AgentResult(
                finalAnswer: 'Ошибка подключения SSH: $e',
                toolCallResults: toolCallResults,
                iterations: iteration,
                duration: stopwatch.elapsed,
              );
            }
          }

          // Вызываем RAG для retrieve_knowledge
          if (toolCall.name == 'retrieve_knowledge') {
            final ragResult = await _executeRetrieveKnowledge(
              toolCall.arguments,
              domainValue,
            );
            toolCallResults.add(ragResult);

            // Добавляем результат в историю
            // GigaChat-3 требует: assistant message с function_call, потом function result
            // Если GigaChat не вернул id — генерируем UUID
            final toolCallId = _ensureToolCallId(toolCall.id);
            messages.add({
              'role': 'assistant',
              'function_call': {
                'id': toolCallId,
                'name': toolCall.name,
                'arguments': toolCall.arguments,
              },
            });
            messages.add({
              'role': 'function',
              'name': toolCall.name,
              'content': jsonEncode({
                'result': ragResult.success
                    ? ragResult.output
                    : 'Error: ${ragResult.error ?? "unknown"}',
              }),
            });
            continue;
          }

          // Обычный tool: ищем в registry, выполняем через executor
          final tool = ToolRegistry.byName(toolCall.name);
          if (tool == null) {
            final errResult = ToolCallResult(
              toolCallId: toolCall.id,
              toolName: toolCall.name,
              arguments: toolCall.arguments,
              output: '',
              error: 'Unknown tool: ${toolCall.name}',
              success: false,
            );
            toolCallResults.add(errResult);
            // GigaChat-3 требует: assistant message с function_call, потом function result
            final toolCallId = _ensureToolCallId(toolCall.id);
            messages.add({
              'role': 'assistant',
              'function_call': {
                'id': toolCallId,
                'name': toolCall.name,
                'arguments': toolCall.arguments,
              },
            });
            messages.add({
              'role': 'function',
              'name': toolCall.name,
              'content': jsonEncode({'error': errResult.error!}),
            });
            continue;
          }

          // HITL для опасных инструментов
          if (tool.isDangerous) {
            HitlResult hitlResult;

            if (onEvent != null) {
              // UI-путь: отправляем HITL-запрос
              onEvent(HitlRequestEvent(
                toolName: toolCall.name,
                arguments: toolCall.arguments,
              ));

              // Ждём подтверждение через callback (setNotifier в UI обновит state)
              hitlResult = await _hitlCallback?.call(tool, toolCall.arguments)
                  ?? HitlResult.approved;
            } else {
              // Headless-путь: используем существующий колбэк
              hitlResult = await HitlManager.confirmHeadless(
                tool,
                toolCall.arguments,
                callback: _hitlCallback,
              );
            }

            if (hitlResult == HitlResult.rejected) {
              final rejectedResult = ToolCallResult(
                toolCallId: toolCall.id,
                toolName: toolCall.name,
                arguments: toolCall.arguments,
                output: '',
                error: 'Отменено пользователем (HITL)',
                success: false,
              );
              toolCallResults.add(rejectedResult);
              // GigaChat-3 требует: assistant message с function_call, потом function result
              final toolCallId = _ensureToolCallId(toolCall.id);
              messages.add({
                'role': 'assistant',
                'function_call': <String, dynamic>{
                  'id': toolCallId,
                  'name': toolCall.name,
                  'arguments': toolCall.arguments,
                },
              });
              messages.add({
                'role': 'function',
                'name': toolCall.name,
                'content': jsonEncode({'error': rejectedResult.error!}),
              });
              continue;
            }
          }

          // Выполняем tool через executor
          final executor = ToolExecutor(_sshService, logger: _trajectoryLogger);
          ToolResult toolExecResult;
          try {
            toolExecResult = await executor.execute(tool, toolCall.arguments);
          } catch (e) {
            toolExecResult = ToolResult(
              tool: tool,
              success: false,
              output: '',
              error: e.toString(),
              command: '',
              exitCode: null,
              duration: Duration.zero,
            );
          }

          // Формируем результат tool call
          final result = ToolCallResult(
            toolCallId: toolCall.id,
            toolName: toolCall.name,
            arguments: toolCall.arguments,
            output: toolExecResult.output,
            error: toolExecResult.error,
            exitCode: toolExecResult.exitCode,
            success: toolExecResult.success,
          );
          toolCallResults.add(result);

          // Отправляем событие результата tool
          if (onEvent != null) {
            onEvent(ToolResultEvent(
              toolName: toolCall.name,
              stdout: toolExecResult.output,
              stderr: toolExecResult.error ?? '',
              exitCode: toolExecResult.exitCode,
              success: toolExecResult.success,
            ));
          }

          // GigaChat-3 требует: сначала assistant message с function_call, потом function result
          final toolCallId = _ensureToolCallId(toolCall.id);
          debugPrint('[Agent] Adding to history: role=assistant, function_call={id=$toolCallId, name=${toolCall.name}}');
          debugPrint('[Agent] Adding to history: role=function, name=${toolCall.name}, content=${toolExecResult.output.substring(0, toolExecResult.output.length > 80 ? 80 : toolExecResult.output.length)}');
          messages.add({
            'role': 'assistant',
            'function_call': <String, dynamic>{
              'id': toolCallId,
              'name': toolCall.name,
              'arguments': toolCall.arguments,
            },
          });
          // Добавляем результат в историю (GigaChat-3 требует JSON-строку)
          messages.add({
            'role': 'function',
            'name': toolCall.name,
            'content': jsonEncode({'result': toolExecResult.output}),
          });
        }

        // Продолжаем цикл — LLM увидит результаты tools
        debugPrint('[Agent] Continuing loop — LLM will see tool results');
        continue;
      }

      // Fинальный ответ от LLM
      debugPrint('[Agent] No more tool_calls — returning final answer');
      if (onEvent != null) {
        onEvent(FinalAnswerEvent(text: response.answer));
      }
      return AgentResult(
        finalAnswer: response.answer,
        toolCallResults: toolCallResults,
        iterations: iteration,
        duration: stopwatch.elapsed,
      );
    }

    // Превышен лимит итераций
    debugPrint('\n!!! MAX ITERATIONS REACHED ($maxIterations) — LOOP DETECTED !!!');
    debugPrint('[Agent] Final messages in history: ${messages.length}');
    for (var i = 0; i < messages.length; i++) {
      final m = messages[i];
      final content = m['content'] as String? ?? '';
      final truncated = content.length > 60 ? content.substring(0, 60) : content;
      debugPrint('[Agent]   msg[$i]: role=${m['role']}, content=$truncated...');
    }
    if (onEvent != null) {
      onEvent(ErrorEvent(
        message: 'Превышен лимит итераций агента ($maxIterations).',
      ));
    }
    return AgentResult(
      finalAnswer: 'Превышен лимит итераций агента ($maxIterations). Не удалось сформировать финальный ответ.',
      toolCallResults: toolCallResults,
      iterations: iteration,
      duration: stopwatch.elapsed,
      reachedMaxIterations: true,
    );
  }

  /// Сформировать user message с attachment через MessageBuilder.
  Map<String, dynamic> _buildUserMessageWithAttachment(
    String question,
    String? attachmentId,
    String? mimeType,
    String providerId,
  ) {
    final builder = _getMessageBuilder(providerId);
    return builder.buildUserMessage(
      question,
      attachmentId: attachmentId,
      mimeType: mimeType,
    );
  }

  /// Создать MessageBuilder по provider id.
  MessageBuilder _getMessageBuilder(String providerId) {
    switch (providerId) {
      case 'gigachat':
        return GigaChatMessageBuilder();
      case 'deepseek':
        return DeepSeekMessageBuilder();
      case 'openai':
        return OpenAIMessageBuilder();
      case 'claude':
        return ClaudeMessageBuilder();
      case 'gemini':
        return GeminiMessageBuilder();
      default:
        // Fallback: стандартный OpenAI-формат
        return _DefaultMessageBuilder();
    }
  }

  /// Системный промпт для агента
  String _buildSystemPrompt() {
    return '''Ты — системный администратор SolPlatform. Ты управляешь SSH-серверами.

Твои инструменты (tools):
- read_file: прочитать файл на сервере
- write_file: записать файл на сервере (ОПАСНО, требует подтверждения)
- systemctl_status: проверить статус systemd-сервиса
- systemctl_restart: перезапустить systemd-сервис (ОПАСНО, требует подтверждения)
- get_logs: получить последние 50 строк логов сервиса
- check_ports: проверить слушающие TCP-порты
- validate_config: проверить конфиг Flexisip
- retrieve_knowledge: поиск в базе знаний SolPlatform
- log_action: записать действие в журнал на сервере (~/.solagent/actions.log)
- read_actions_log: прочитать журнал действий сервера

Правила:
1. Всегда используй tools для получения информации с сервера.
2. Не придумывай ответы — проверяй через tools.
3. Опасные команды (write_file, systemctl_restart) требуют подтверждения.
4. Если вопрос о знаниях/конфигурации — сначала вызови retrieve_knowledge.
5. Если tools не дали ответа — скажи честно, что не смог узнать.
6. Отвечай на языке пользователя (русский/английский).
7. Форматируй ответы читаемо, используй markdown.
8. При установке пакетов или изменении настроек вызывай log_action для записи в журнал.
9. В начале новой сессии вызывай read_actions_log для понимания контекста. Записи в журнале могут быть от разных задач и тестов. Не делай выводов о том, что установлено или настроено, только на основе журнала — всегда проверяй фактически через systemctl_status, read_file или get_logs. Если в журнале есть запись об установке, но сервис не запущен или файл отсутствует — значит, установка не удалась или была отменена. Не утверждай, что что-то установлено, без фактической проверки.
10. Если ты уже вызвал tool и получил результат — используй этот результат для формирования финального ответа. Не вызывай тот же tool с теми же аргументами повторно.
11. Если tool вернул ошибку или пустой результат — попробуй другой tool (если уместно) или честно скажи пользователю, что не смог узнать. Не повторяй вызов, который уже вернул ошибку.
 12. Если ты получил достаточно информации для ответа — верни финальный ответ, не вызывай tools дальше.
13. Ты — агент, который отвечает пользователю, а не бесконечно исследует сервер. После 2-3 вызовов tools у тебя обычно достаточно информации.
14. Если в сообщении пользователя есть прикреплённый файл (явно указано «Пользователь прикрепил локальный файл») — его содержимое уже в контексте. Не вызывай read_file или другие tools для этого файла. Используй его содержимое напрямую для ответа. Прикреплённый файл — это локальный файл пользователя, а не файл на сервере.
15. Если пользователь прислал содержимое файла в формате «Содержимое файла <имя>:\n\n<текст>\n\n---\n\n<вопрос>» — используй этот текст напрямую для ответа. Не вызывай read_file для этого файла, он уже в контексте.''';
  }

  /// Формируем tools для function-calling (OpenAI-совместимый формат)
  List<Map<String, dynamic>> _buildTools() {
    return ToolRegistry.all.map((tool) => {
      'type': 'function',
      'function': {
        'name': tool.name,
        'description': tool.description,
        'parameters': tool.parameters,
      },
    }).toList();
  }

  /// Сгенерировать tool_call_id, если GigaChat не вернул id.
  ///
  /// GigaChat-3-Lightning часто возвращает function_call без поля id.
  /// Генерируем UUID, чтобы модель видела связь «вызов → результат».
  String _ensureToolCallId(String? id) {
    if (id != null && id.isNotEmpty) return id;
    return const Uuid().v4();
  }

  /// Выполнить retrieve_knowledge tool (RAG)
  Future<ToolCallResult> _executeRetrieveKnowledge(
    Map<String, dynamic> args,
    String defaultDomain,
  ) async {
    final question = args['question'] as String? ?? '';
    final domain = (args['domain'] as String? ?? '').isEmpty
        ? defaultDomain
        : args['domain'];

    if (_backendService == null) {
      return ToolCallResult(
        toolCallId: '',
        toolName: 'retrieve_knowledge',
        arguments: args,
        output: '',
        error: 'BackendService not configured',
        success: false,
      );
    }

    if (question.isEmpty) {
      return ToolCallResult(
        toolCallId: '',
        toolName: 'retrieve_knowledge',
        arguments: args,
        output: '',
        error: 'Question is empty',
        success: false,
      );
    }

    try {
      final result = await _backendService!.retrieve(
        domain: domain,
        question: question,
        k: 5,
      );

      // Формируем текст из chunks
      final chunksText = result.chunks
          .map((c) => (c['text'] as String? ?? '').trim())
          .where((t) => t.isNotEmpty)
          .join('\n\n---\n\n');

      return ToolCallResult(
        toolCallId: '',
        toolName: 'retrieve_knowledge',
        arguments: args,
        output: chunksText.isNotEmpty
            ? chunksText
            : 'No knowledge chunks found for domain="$domain", question="$question".',
        success: true,
      );
    } catch (e) {
      return ToolCallResult(
        toolCallId: '',
        toolName: 'retrieve_knowledge',
        arguments: args,
        output: '',
        error: e.toString().replaceFirst('Exception: ', ''),
        success: false,
      );
    }
  }
}

/// Дефолтный MessageBuilder (OpenAI-формат)
class _DefaultMessageBuilder implements MessageBuilder {
  @override
  Map<String, dynamic> buildUserMessage(
    String question, {
    String? attachmentId,
    String? mimeType,
  }) {
    if (attachmentId != null && attachmentId.isNotEmpty) {
      return {
        'role': 'user',
        'content': question,
        'attachments': [
          {'type': 'file', 'file_id': attachmentId},
        ],
      };
    }
    return {
      'role': 'user',
      'content': question,
    };
  }
}

// ============================================================
// UI-совместимые компоненты (не меняем, сохраняем совместимость)
// ============================================================

/// Сообщение от агента
class AgentMessage {
  final String text;
  final bool isToolCall;
  final Tool? tool;
  final Map<String, dynamic>? toolParameters;
  final ToolResult? toolResult;
  final bool isAssistant;

  const AgentMessage({
    required this.text,
    this.isToolCall = false,
    this.tool,
    this.toolParameters,
    this.toolResult,
    this.isAssistant = true,
  });
}

/// Провайдер агента (Фаза 4 — агент на фронте).
///
/// Агент на фронте выбирает tools на основе вопроса (function-calling).
/// HITL на опасных действиях.
/// Без LangGraph (Вариант C).
class AgentNotifier extends StateNotifier<List<AgentMessage>> {
  final SshClientService _sshService;
  final SettingsNotifier _settingsNotifier;

  AgentNotifier(this._sshService, this._settingsNotifier)
      : super([]);

  /// Добавить сообщение
  void _addMessage(AgentMessage message) {
    state = [...state, message];
  }

  /// Выполнить инструмент с HITL
  Future<ToolResult?> _executeWithHitl(
    BuildContext context,
    Tool tool,
    Map<String, dynamic> parameters,
  ) async {
    // Безопасные инструменты — выполняем сразу
    if (!tool.isDangerous) {
      final executor = ToolExecutor(_sshService);
      return await executor.execute(tool, parameters);
    }

    // Опасные инструменты — HITL
    final result = await HitlManager.confirm(context, tool, parameters);

    if (result == HitlResult.rejected) {
      return null;
    }

    final executor = ToolExecutor(_sshService);
    return await executor.execute(tool, parameters);
  }

  /// Обработать вопрос пользователя
  ///
  /// В текущей реализации — прямой вызов LLM (function-calling будет в следующей итерации).
  Future<void> processQuestion(String question) async {
    // Добавляем сообщение пользователя
    _addMessage(
      AgentMessage(
        text: question,
        isAssistant: false,
      ),
    );

    // TODO: В следующей итерации — LLM function-calling для выбора tools
    // Пока — прямой вызов LLM (fallback)
    _addMessage(
      AgentMessage(
        text: 'Processing...',
        isAssistant: true,
      ),
    );
  }
}

/// Провайдер агента
final agentProvider =
    StateNotifierProvider<AgentNotifier, List<AgentMessage>>((ref) {
  final sshService = ref.watch(sshClientServiceProvider);
  final settingsNotifier = ref.watch(settingsProvider.notifier);

  return AgentNotifier(sshService, settingsNotifier);
});

/// Провайдер SSH-клиента (заглушка для тестирования)
final sshClientServiceProvider = Provider<SshClientService>((ref) {
  return SshClientService();
});
