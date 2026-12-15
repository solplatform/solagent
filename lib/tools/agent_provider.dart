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
import 'hitl_manager.dart';
import 'tool.dart';
import 'tool_executor.dart';
import 'trajectory_logger.dart';

/// Простой хеш для аргументов инструмента.
String _argsHash(Map<String, dynamic> args) {
  final sorted = args.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
  final parts = sorted.map((e) => '${e.key}=${e.value}');
  return parts.join('|');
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
  final int maxIterations;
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
    this.maxIterations = 5,
    bool ragEnabled = true,
  })  : _chatService = chatService,
        _sshService = sshService,
        _backendService = backendService,
        _profile = profile,
        _apiKey = apiKey,
        _trajectoryLogger = trajectoryLogger ?? TrajectoryLogger(),
        _hitlCallback = hitlCallback,
        _userInputCallback = userInputCallback,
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
  }) async {
    final stopwatch = Stopwatch()..start();
    final domainValue = domain ?? '';

    // System prompt for agent — выбираем в зависимости от RAG или используем override
    final systemPrompt = systemPromptOverride ?? (_ragEnabled
        ? AgentPrompts.systemPrompt
        : AgentPrompts.systemPromptNoRag);

    // История сообщений: system + user
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
    ];

    // Используем MessageBuilder для формирования user message с attachment
    final providerId = _profile.providerId;
    final userMessage = _buildUserMessageWithAttachment(
      question, attachmentId, mimeType, providerId,
    );
    messages.add(userMessage);

    final toolCallResults = <ToolCallResult>[];
    int iteration = 0;
    bool sshConnected = false;

    // Loop breaker: любые 2 ошибки инструментов подряд → принудительная остановка.
    // Не зависит от имени tool или аргументов — если два tool call вернули ошибку
    // (success == false) — цикл прерывается без вызова LLM.
    int _consecutiveErrorCount = 0;
    const _maxConsecutiveErrors = 2;

    // Loop breaker: отслеживание повторяющихся tool calls (успешных).
    // Если LLM вызывает тот же tool с теми же аргументами повторно — это loop.
    final Set<String> _calledTools = {};

    // Если есть SSH-сервис — подключаемся при первом tool call
    SshClientService? effectiveSshService;
    if (profile != null && sshServiceOverride != null) {
      effectiveSshService = sshServiceOverride;
    }

    // Принудительный вызов retrieve_knowledge для вопросов о знаниях.
    // Если RAG включён и вопрос содержит ключевые слова, но LLM на 1-й итерации
    // не вызвал retrieve_knowledge — вызываем его сами, чтобы LLM увидел chunks.
    bool _isKnowledgeQuestion(String q) {
      final lower = q.toLowerCase();
      return lower.contains('установ') ||
          lower.contains('настрой') ||
          lower.contains('план') ||
          lower.contains('как ') ||
          lower.contains('install') ||
          lower.contains('setup') ||
          lower.contains('configure') ||
          lower.contains('configur') ||
          lower.contains('knowledge') ||
          lower.contains('документ');
    }

    while (iteration < maxIterations) {
      iteration++;

      // На первой итерации — принудительный RAG для вопросов о знаниях
      if (_ragEnabled && iteration == 1 && _isKnowledgeQuestion(question)) {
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
          messages.add({
            'role': 'assistant',
            'function_call': {
              'id': ragToolCallId,
              'name': 'retrieve_knowledge',
              'arguments': {'domain': '', 'question': question},
            },
          });
          messages.add({
            'role': 'function',
            'name': 'retrieve_knowledge',
            'content': jsonEncode({
              'result': 'No active domain selected. Please select a domain in settings.',
            }),
          });
          debugPrint(
            '[Agent] Forced retrieve_knowledge skipped: no active domain',
          );
          continue;
        }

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
        messages.add({
          'role': 'assistant',
          'function_call': {
            'id': ragToolCallId,
            'name': 'retrieve_knowledge',
            'arguments': {'domain': activeDomainValue, 'question': question},
          },
        });
        messages.add({
          'role': 'function',
          'name': 'retrieve_knowledge',
          'content': jsonEncode({
            'result': ragResult.success
                ? ragResult.output
                : 'Error: ${ragResult.error ?? "unknown"}',
          }),
        });
        debugPrint(
          '[Agent] Forced retrieve_knowledge on iteration 1: domain="$activeDomainValue" success=${ragResult.success}',
        );
        // Продолжаем цикл — LLM увидит chunks
        continue;
      }

      debugPrint('\n========== ITERATION $iteration / $maxIterations ==========');
      debugPrint('[Agent] Messages in history: ${messages.length}');

      // Формируем tools для function-calling
      final tools = _buildTools();

      // Вызываем LLM
      final preset = builtInPresets.firstWhere(
        (p) => p.id == _profile.providerId,
        orElse: () => builtInPresets.first,
      );
      ChatApiResponse response;
      try {
        response = await _chatService.sendMessage(
          messages: messages,
          apiKey: _apiKey,
          model: _profile.model.isEmpty ? 'gpt-4o' : _profile.model,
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

          // Loop breaker: повторяющийся tool call с теми же аргументами
          final callKey = '${toolCall.name}::${_argsHash(toolCall.arguments)}';
          if (_calledTools.contains(callKey)) {
            debugPrint(
              '[Agent] LOOP BREAKER TRIGGERED: repeated tool call ${toolCall.name}(${toolCall.arguments})',
            );
            final localizedError =
                'Инструмент `${toolCall.name}` уже вызывался с такими аргументами. Сервис временно недоступен, попробуйте позже.';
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
          _calledTools.add(callKey);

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

            // retrieve_knowledge error — стоп НЕМЕДЛЕННО, не даём LLM вызывать другие tools
            if (!ragResult.success) {
              debugPrint(
                '[Agent] RAG error — immediate stop: ${ragResult.error ?? ragResult.output}',
              );
              final localizedError =
                  'База знаний (RAG) временно недоступна (ошибка: ${ragResult.error ?? ragResult.output}). Попробуйте позже или проверьте бэкенд.';
              debugPrint('[Agent] Returning RAG error answer: $localizedError');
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
            // Успешный RAG — сбрасываем счётчик ошибок
            _consecutiveErrorCount = 0;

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

            // Loop breaker для неизвестного tool
            if (errResult.error != null) {
              _consecutiveErrorCount++;
              if (_consecutiveErrorCount >= _maxConsecutiveErrors) {
                debugPrint(
                  '[Agent] LOOP BREAKER TRIGGERED: $_maxConsecutiveErrors consecutive tool errors',
                );
                final localizedError =
                    'Сервис временно недоступен (ошибка: ${errResult.error}). Попробуйте позже.';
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
              _consecutiveErrorCount = 0;
            }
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

              // HITL rejection сбрасывает счётчик ошибок (не ошибка сервиса)
              _consecutiveErrorCount = 0;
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

          // Loop breaker: любые 2 ошибки подряд → стоп
          if (!result.success) {
            _consecutiveErrorCount++;
            debugPrint(
              '[Agent] Loop breaker: consecutive errors=$_consecutiveErrorCount (max=$_maxConsecutiveErrors)',
            );
            if (_consecutiveErrorCount >= _maxConsecutiveErrors) {
              debugPrint(
                '[Agent] LOOP BREAKER TRIGGERED: $_maxConsecutiveErrors consecutive tool errors',
              );
              final localizedError =
                  'Сервис временно недоступен (ошибка: ${result.error ?? result.output}). Попробуйте позже.';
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
            _consecutiveErrorCount = 0;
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
