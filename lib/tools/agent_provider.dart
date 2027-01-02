import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../data/active_domain_store.dart';
import '../../data/domain_store.dart';
import '../../features/chat/backend_service.dart';
import '../../features/chat/chat_service.dart';
import '../../features/settings/settings_provider.dart';
import '../../models/llm_profile.dart';
import '../../models/server_profile.dart';
import '../../services/attachment/claude_message_builder.dart';
import '../../services/attachment/deepseek_message_builder.dart';
import '../../services/attachment/gemini_message_builder.dart';
import '../../services/attachment/gigachat_message_builder.dart';
import '../../services/attachment/message_builder.dart';
import '../../services/attachment/openai_message_builder.dart';
import '../../ssh/ssh_client_service.dart';
import '../../ssh/ssh_errors.dart';
import '../../prompts/agent_prompts.dart';
import 'agent_event.dart';
import 'agent_mode.dart';
import 'hitl_manager.dart';
import 'intent_classifier.dart';
import 'tool.dart';
import 'tool_executor.dart';
import 'trajectory_logger.dart';

/// Собрать пару сообщений истории «вызов инструмента → результат» в формате
/// конкретного провайдера.
///
/// - GigaChat (`legacyFunctionCall: true`): `assistant.function_call` +
///   `role: function` — проверенный формат GigaChat-3 (`arguments` — объект,
///   результат — JSON-строка);
/// - OpenAI / Grok / OpenRouter / DeepSeek: стандартный OpenAI tool-calling —
///   `assistant.tool_calls` (`arguments` — JSON-строка) + `role: tool`
///   с `tool_call_id`. Legacy-формат `role: function` эти провайдеры
///   не принимают (а `function_call.arguments` обязан быть строкой).
@visibleForTesting
List<Map<String, dynamic>> buildToolHistoryMessages({
  required bool legacyFunctionCall,
  required String id,
  required String name,
  required Map<String, dynamic> arguments,
  required Object result,
}) {
  final resultContent = result is String ? result : jsonEncode(result);
  if (legacyFunctionCall) {
    return [
      {
        'role': 'assistant',
        'function_call': {
          'id': id,
          'name': name,
          'arguments': arguments,
        },
      },
      {
        'role': 'function',
        'name': name,
        'content': resultContent,
      },
    ];
  }
  return [
    {
      'role': 'assistant',
      // Пустой content допустим вместе с tool_calls (OpenAI/DeepSeek/xAI),
      // но некоторые провайдеры требуют само поле — поэтому ставим ''.
      'content': '',
      'tool_calls': [
        {
          'id': id,
          'type': 'function',
          'function': {
            'name': name,
            'arguments': jsonEncode(arguments),
          },
        },
      ],
    },
    {
      'role': 'tool',
      'tool_call_id': id,
      'content': resultContent,
    },
  ];
}

/// Простой хеш для аргументов инструмента.
String _argsHash(Map<String, dynamic> args) {
  final sorted = args.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
  final parts = sorted.map((e) => '${e.key}=${e.value}');
  return parts.join('|');
}

/// Признак «вопроса о знаниях»: для таких вопросов в consultant-чате
/// принудительно вызывается retrieve_knowledge на 1-й итерации (не съедая
/// итерацию цикла).
///
/// Кроме how-to/установки/настройки сюда входят симптомы и ошибки
/// («не могу зайти под admin, логин или пароль неверные», «не работает»):
/// без RAG модель начинает перебирать команды наугад и упирается в лимит
/// итераций вместо того, чтобы взять рецепт из базы знаний домена.
@visibleForTesting
bool isKnowledgeQuestion(String q) {
  final lower = q.toLowerCase();
  const markers = <String>[
    // how-to / установка / настройка / документация
    'установ', 'настрой', 'план', 'как ', 'install', 'setup', 'configure',
    'configur', 'knowledge', 'документ',
    // симптомы / ошибки / диагностика
    'не могу', 'не работает', 'не запуска', 'не отвеча', 'не подходит',
    'ошибка', 'проблем', 'неверн', 'почему', 'почин', 'исправ', 'сброс',
    'reset', 'пароль', 'логин', 'войти', 'зайти', 'вход', 'доступ',
    'диагност', 'diagnos', 'troubleshoot', 'error', 'fail',
    '401', '403', '404',
  ];
  return markers.any(lower.contains);
}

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
  final LlmProfile _profile;
  final String _apiKey;
  final TrajectoryLogger _trajectoryLogger;
  final HitlConfirmCallback? _hitlCallback;
  final UserInputCallback? _userInputCallback;

  /// Режим работы агента (consultant / research / diagnostics).
  final AgentMode mode;
  final int? _maxIterationsOverride;

  /// Максимальное число итераций агентного цикла (по умолчанию — по режиму).
  int get maxIterations => _maxIterationsOverride ?? mode.defaultMaxIterations;

  final bool _ragEnabled;

  AgentProvider({
    required ChatService chatService,
    required SshClientService sshService,
    BackendService? backendService,
    required LlmProfile profile,
    required String apiKey,
    TrajectoryLogger? trajectoryLogger,
    HitlConfirmCallback? hitlCallback,
    UserInputCallback? userInputCallback,
    this.mode = AgentMode.consultant,
    int? maxIterations,
    bool ragEnabled = true,
  })  : _chatService = chatService,
        _sshService = sshService,
        _backendService = backendService,
        _profile = profile,
        _apiKey = apiKey,
        _trajectoryLogger = trajectoryLogger ?? TrajectoryLogger(),
        _hitlCallback = hitlCallback,
        _userInputCallback = userInputCallback,
        _maxIterationsOverride = maxIterations,
        _ragEnabled = ragEnabled;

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
  /// [domain] — домен для RAG (если null — берётся из ActiveDomainStore).
  /// [attachmentId] — идентификатор загруженного файла (если есть).
  /// [mimeType] — MIME-тип attachment.
  /// [systemPromptOverride] — кастомный системный промпт (если null — используется AgentPrompts.systemPrompt/systemPromptNoRag).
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
    String? systemPromptOverride,
    List<Map<String, dynamic>>? history,
    String? environmentContext,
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
      systemPromptOverride: systemPromptOverride,
      history: history,
      environmentContext: environmentContext,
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
    String? systemPromptOverride,
    List<Map<String, dynamic>>? history,
    String? environmentContext,
  }) async {
    final stopwatch = Stopwatch()..start();
    final domainValue = domain ?? '';

    // System prompt: override -> промпт по режиму; факты среды (если есть) идут
    // отдельным блоком, чтобы модель сразу видела базовую разведку.
    final basePrompt = systemPromptOverride ?? _systemPromptForMode();
    var envBlock = (environmentContext ?? '').trim();
    if (envBlock.contains('stale="true"')) {
      envBlock = '$envBlock\n\n'
          'NOTE: environment facts or reports above are marked stale="true" — '
          'they may be outdated. Re-verify the relevant facts with tools '
          '(run_command, systemctl_status, get_logs, check_ports, ...) before '
          'relying on them.';
    }
    final systemPrompt =
        envBlock.isEmpty ? basePrompt : '$basePrompt\n\n$envBlock';

    // История сообщений: system + предыдущие ходы + текущий user
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
    ];
    if (history != null) {
      for (final msg in history) {
        final role = msg['role'] as String?;
        final content = msg['content'] as String?;
        if ((role == 'user' || role == 'assistant') &&
            content != null &&
            content.trim().isNotEmpty) {
          messages.add({'role': role, 'content': content});
        }
      }
    }

    // Используем MessageBuilder для формирования user message с attachment
    final providerId = _profile.providerId;
    final userMessage = _buildUserMessageWithAttachment(
      question, attachmentId, mimeType, providerId,
    );
    messages.add(userMessage);

    final toolCallResults = <ToolCallResult>[];
    int iteration = 0;
    bool sshConnected = false;

    // Loop breaker: считаем только инфраструктурные ошибки (SSH/транспорт,
    // exitCode == null). Non-zero exit команды — это факт, а не сбой сервиса.
    int consecutiveErrorCount = 0;
    const maxConsecutiveErrors = 3;

    // Счётчик одинаковых tool call (защита от зацикливания без жёсткого стопа).
    final Map<String, int> toolCallCounts = {};

    // Если есть SSH-сервис — подключаемся при первом tool call
    SshClientService? effectiveSshService;
    if (profile != null && sshServiceOverride != null) {
      effectiveSshService = sshServiceOverride;
    }

    // Принудительный вызов retrieve_knowledge для вопросов о знаниях
    // (how-to/установка/настройка и симптомы/ошибки — см. isKnowledgeQuestion).
    // Если RAG включён, а LLM на 1-й итерации сам не вызвал retrieve_knowledge —
    // вызываем его сами, чтобы LLM увидел chunks базы знаний домена.

    while (iteration < maxIterations) {
      iteration++;

      // На первой итерации — принудительный RAG только в обычном чате.
      // В режимах research/diagnostics модель сама решает, когда звать RAG.
      final preset = builtInPresets.firstWhere(
        (p) => p.id == _profile.providerId,
        orElse: () => builtInPresets.first,
      );
      final needsRag = _ragEnabled &&
          mode == AgentMode.consultant &&
          iteration == 1 &&
          await IntentClassifier().isKnowledgeQuestion(
            question,
            chatService: _chatService,
            providerId: _profile.providerId,
            apiKey: _apiKey,
            model: _profile.model,
            baseUrl: preset.baseUrl,
          );
      if (needsRag) {
        // Берём домен из ActiveDomainStore, а не из аргумента (который может быть "")
        String? activeDomainId;
        try {
          activeDomainId = await ActiveDomainStore().getActiveDomainId();
        } catch (_) {}

        if (activeDomainId == null || activeDomainId.isEmpty) {
          // Нет активного домена — не вызываем RAG, сообщаем LLM
          final noDomainResult = ToolCallResult(
            toolCallId: '',
            toolName: 'retrieve_knowledge',
            arguments: {'domain': '', 'question': question},
            output: '',
            error: 'No active domain selected. Please select a domain in settings.',
            success: false,
          );
          toolCallResults.add(noDomainResult);

          final ragToolCallId = const Uuid().v4();
          _appendToolHistory(
            messages,
            id: ragToolCallId,
            name: 'retrieve_knowledge',
            arguments: {'domain': '', 'question': question},
            result: {
              'result':
                  'No active domain selected. Please select a domain in settings.',
            },
          );
          debugPrint(
            '[Agent] Forced retrieve_knowledge skipped: no active domain',
          );
        } else {
        String activeDomainValue = '';
        try {
          final domain = await DomainStore().getById(activeDomainId);
          activeDomainValue = domain?.value ?? '';
        } catch (e) {
          debugPrint('[Agent] DomainStore getById failed: $e');
        }

        final ragResult = await _executeRetrieveKnowledge(
          {'domain': activeDomainValue, 'question': question},
          activeDomainValue,
        );
        toolCallResults.add(ragResult);

        // Добавляем как function call/result в историю
        final ragToolCallId = const Uuid().v4();
        _appendToolHistory(
          messages,
          id: ragToolCallId,
          name: 'retrieve_knowledge',
          arguments: {'domain': activeDomainValue, 'question': question},
          result: {
            'result': ragResult.success
                ? ragResult.output
                : 'Error: ${ragResult.error ?? "unknown"}',
          },
        );
        debugPrint(
          '[Agent] Forced retrieve_knowledge on iteration 1: domain="$activeDomainValue" success=${ragResult.success}',
        );
        }
      }

      debugPrint('\n========== ITERATION $iteration / $maxIterations ==========');
      debugPrint('[Agent] Messages in history: ${messages.length}');

      // Формируем tools для function-calling
      final tools = _buildTools();

      // Вызываем LLM
      ChatApiResponse response;
      try {
        response = await _chatService.sendMessage(
          messages: messages,
          apiKey: _apiKey,
          model: _profile.model.trim().isEmpty
              ? preset.defaultModel
              : _profile.model,
          baseUrl: preset.baseUrl,
          providerId: _profile.providerId,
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

          // Повторный вызов с теми же аргументами не запрещаем (состояние
          // могло измениться). После 3 повторов возвращаем модели пояснение,
          // не выполняя команду, чтобы не зацикливаться.
          final callKey = '${toolCall.name}::${_argsHash(toolCall.arguments)}';
          final callCount = (toolCallCounts[callKey] ?? 0) + 1;
          toolCallCounts[callKey] = callCount;
          if (callCount > 3) {
            final repeatedError =
                'Identical call ${toolCall.name}(${toolCall.arguments}) was already executed ${callCount - 1} times. Change the approach or conclude.';
            debugPrint('[Agent] Repeat limit hit: $repeatedError');
            final toolCallId = _ensureToolCallId(toolCall.id);
            _appendToolHistory(
              messages,
              id: toolCallId,
              name: toolCall.name,
              arguments: toolCall.arguments,
              result: {'error': repeatedError},
            );
            continue;
          }

          // Отправляем событие вызова tool
          if (onEvent != null) {
            onEvent(ToolCallEvent(
              toolName: toolCall.name,
              arguments: toolCall.arguments,
            ));
          }

          // Подключаем SSH при первом tool call если нужно
          if (effectiveSshService != null && !sshConnected) {
            if (effectiveSshService.state == SshConnectionState.connected) {
              sshConnected = true;
            } else {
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
          }

          // Вызываем RAG для retrieve_knowledge
          if (toolCall.name == 'retrieve_knowledge') {
            final ragResult = await _executeRetrieveKnowledge(
              toolCall.arguments,
              domainValue,
            );
            toolCallResults.add(ragResult);

            // Ошибка RAG не фатальна: возвращаем её модели как результат
            // инструмента, чтобы она могла продолжить по фактам с сервера.
            if (!ragResult.success) {
              debugPrint(
                '[Agent] RAG error (continuing with server facts): '
                '${ragResult.error ?? ragResult.output}',
              );
            } else {
              consecutiveErrorCount = 0;
            }

            // Добавляем результат в историю (формат зависит от провайдера).
            // Если провайдер не вернул id — генерируем UUID.
            final toolCallId = _ensureToolCallId(toolCall.id);
            _appendToolHistory(
              messages,
              id: toolCallId,
              name: toolCall.name,
              arguments: toolCall.arguments,
              result: {
                'result': ragResult.success ? ragResult.output : '',
                if (!ragResult.success)
                  'error': ragResult.error ?? ragResult.output,
              },
            );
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

            // Неизвестный инструмент — возвращаем ошибку модели, не рушим цикл.
            debugPrint('[Agent] Unknown tool requested: ${toolCall.name}');
            final toolCallId = _ensureToolCallId(toolCall.id);
            _appendToolHistory(
              messages,
              id: toolCallId,
              name: toolCall.name,
              arguments: toolCall.arguments,
              result: {'error': errResult.error!},
            );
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

              // HITL rejection сбрасывает счётчик ошибок (не ошибка сервиса)
              consecutiveErrorCount = 0;
              final toolCallId = _ensureToolCallId(toolCall.id);
              _appendToolHistory(
                messages,
                id: toolCallId,
                name: toolCall.name,
                arguments: toolCall.arguments,
                result: {'error': rejectedResult.error!},
              );
              continue;
            }
          }

          // Выполняем tool через executor
          final executor = ToolExecutor(_sshService, logger: _trajectoryLogger, onUserInput: _userInputCallback);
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

          // Loop breaker: считаем только инфраструктурные ошибки (exitCode == null).
          // Non-zero exit команды — это факт (файла/юнита нет), а не сбой сервиса.
          if (!result.success && result.exitCode == null) {
            consecutiveErrorCount++;
            debugPrint(
              '[Agent] Loop breaker: consecutive infra errors=$consecutiveErrorCount (max=$maxConsecutiveErrors)',
            );
            if (consecutiveErrorCount >= maxConsecutiveErrors) {
              debugPrint(
                '[Agent] LOOP BREAKER TRIGGERED: $maxConsecutiveErrors consecutive infra errors',
              );
              final localizedError =
                  'SSH/транспорт недоступен (ошибка: ${result.error ?? result.output}). Попробуйте позже.';
              debugPrint('[Agent] Returning loop breaker answer: $localizedError');
              if (onEvent != null) {
                onEvent(ErrorEvent(message: localizedError));
              }
              return AgentResult(
                finalAnswer: localizedError,
                toolCallResults: toolCallResults,
                iterations: iteration,
                duration: stopwatch.elapsed,
              );
            }
          } else {
            consecutiveErrorCount = 0;
          }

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

          // Результат tool call в историю — формат зависит от провайдера:
          // GigaChat — function_call/role:function, остальные — tool_calls/role:tool.
          final toolCallId = _ensureToolCallId(toolCall.id);
          debugPrint('[Agent] Adding to history: tool=${toolCall.name}, id=$toolCallId, legacy=$_isGigaChat');
          // ВАЖНО: передаём exitCode и stderr — без них модель не видит,
          // что команда упала, и не может строить гипотезы.
          _appendToolHistory(
            messages,
            id: toolCallId,
            name: toolCall.name,
            arguments: toolCall.arguments,
            result: {
              'result': _truncateToolOutput(toolExecResult.output),
              'stderr': _truncateToolOutput(toolExecResult.error ?? ''),
              'exitCode': toolExecResult.exitCode,
              'success': toolExecResult.success,
            },
          );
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



  /// Выбрать системный промпт по режиму (если не передан override).
  String _systemPromptForMode() {
    switch (mode) {
      case AgentMode.research:
        return AgentPrompts.researchPrompt;
      case AgentMode.diagnostics:
        return AgentPrompts.diagnosticsPrompt;
      case AgentMode.consultant:
        return _ragEnabled
            ? AgentPrompts.systemPrompt
            : AgentPrompts.systemPromptNoRag;
    }
  }

  /// Обрезать длинный вывод инструмента (голова + хвост), чтобы не раздувать контекст.
  static String _truncateToolOutput(String value, {int maxLength = 40000}) {
    if (value.length <= maxLength) return value;
    final head = maxLength ~/ 2;
    final tail = maxLength - head;
    final omitted = value.length - maxLength;
    return '${value.substring(0, head)}\n... [$omitted chars omitted] ...\n'
        '${value.substring(value.length - tail)}';
  }

  /// Формируем tools для function-calling (OpenAI-совместимый формат)
  ///
  /// Если RAG отключён (_ragEnabled == false), retrieve_knowledge
  /// исключается из списка — LLM не увидит этот tool.
  List<Map<String, dynamic>> _buildTools() {
    final tools = ToolRegistry.all;
    // Exclude retrieve_knowledge when RAG is disabled
    final effectiveTools = _ragEnabled
        ? tools
        : tools.where((t) => t.name != 'retrieve_knowledge');

    return effectiveTools.map((tool) => {
      'type': 'function',
      'function': {
        'name': tool.name,
        'description': tool.description,
        'parameters': tool.parameters,
      },
    }).toList();
  }

  /// GigaChat принимает только свой legacy-формат истории вызовов
  /// (`function_call` + `role: function`), остальные провайдеры —
  /// стандартный OpenAI tool-calling (`tool_calls` + `role: tool`).
  bool get _isGigaChat => _profile.providerId == 'gigachat';

  /// Добавить в историю пару «вызов инструмента → результат» в формате
  /// текущего провайдера (см. [buildToolHistoryMessages]).
  void _appendToolHistory(
    List<Map<String, dynamic>> messages, {
    required String id,
    required String name,
    required Map<String, dynamic> arguments,
    required Object result,
  }) {
    messages.addAll(buildToolHistoryMessages(
      legacyFunctionCall: _isGigaChat,
      id: id,
      name: name,
      arguments: arguments,
      result: result,
    ));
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
      final result = await _backendService.retrieve(
        domain: domain,
        question: question,
        k: 8,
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
  AgentNotifier()
      : super([]);

  /// Добавить сообщение
  void _addMessage(AgentMessage message) {
    state = [...state, message];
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
  return AgentNotifier();
});

/// Провайдер SSH-клиента (заглушка для тестирования)
final sshClientServiceProvider = Provider<SshClientService>((ref) {
  return SshClientService();
});
