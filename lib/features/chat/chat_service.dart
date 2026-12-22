import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../core/exceptions.dart';
import '../../features/settings/settings_provider.dart';
import '../../services/gigachat_auth_service.dart';

/// Tool call от LLM
class ToolCall {
  final String id;
  final String name;
  final Map<String, dynamic> arguments;

  const ToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  @override
  String toString() => 'ToolCall(id=$id, name=$name, args=$arguments)';
}

/// Ответ от LLM-провайдера
class ChatApiResponse {
  final String answer;
  final List<ToolCall> toolCalls;

  const ChatApiResponse({
    required this.answer,
    this.toolCalls = const [],
  });

  /// Есть ли tool_calls в ответе
  bool get hasToolCalls => toolCalls.isNotEmpty;

  /// Парсит ответ OpenAI-совместимого API (GigaChat, OpenAI, Grok, DeepSeek, OpenRouter)
  factory ChatApiResponse.fromJson(Map<String, dynamic> json) {
    if (json['choices'] is List && json['choices'].isNotEmpty) {
      final choice = json['choices'][0] as Map<String, dynamic>;
      final message = choice['message'] as Map<String, dynamic>?;
      if (message != null) {
        final toolCallsRaw = message['tool_calls'] as List?;
        List<ToolCall> toolCalls = [];
        if (toolCallsRaw != null && toolCallsRaw.isNotEmpty) {
          toolCalls = toolCallsRaw.map((tc) {
            final tcMap = tc as Map<String, dynamic>;
            final id = tcMap['id'] as String? ?? '';
            final fn = tcMap['function'] as Map<String, dynamic>? ?? {};
            final name = fn['name'] as String? ?? '';
            final argsRaw = fn['arguments'] as String? ?? '{}';
            Map<String, dynamic> arguments;
            try {
              arguments = Map<String, dynamic>.from(jsonDecode(argsRaw) as Map);
            } catch (_) {
              arguments = {};
            }
            return ToolCall(id: id, name: name, arguments: arguments);
          }).toList();
        }

        if (toolCalls.isEmpty) {
          final fnCall = message['function_call'] as Map<String, dynamic>?;
          if (fnCall != null) {
            final id = fnCall['id'] as String? ?? '';
            final name = fnCall['name'] as String? ?? '';
            final argsRaw = fnCall['arguments'];
            Map<String, dynamic> arguments;
            if (argsRaw is String) {
              try {
                arguments = Map<String, dynamic>.from(jsonDecode(argsRaw) as Map);
              } catch (_) {
                arguments = {};
              }
            } else if (argsRaw is Map) {
              arguments = Map<String, dynamic>.from(argsRaw);
            } else {
              arguments = {};
            }
            toolCalls = [ToolCall(id: id, name: name, arguments: arguments)];
          }
        }

        final content = message['content'] as String?;
        if (content != null && content.isNotEmpty) {
          return ChatApiResponse(answer: content, toolCalls: toolCalls);
        }
        if (toolCalls.isNotEmpty) {
          return ChatApiResponse(answer: '', toolCalls: toolCalls);
        }
      }
    }
    return ChatApiResponse(answer: json['answer'] as String? ?? 'Empty response from server');
  }
}

/// Сервис для работы с LLM-провайдерами
class ChatService {
  final Dio _dio;

  /// Уникальный идентификатор клиента для GigaChat (привязка файлов к generation)
  static const _clientId = 'sol-agent-client';

  ChatService(this._dio);

  /// Получить токен GigaChat (через GigachatAuthService с кэшированием).
  Future<String> _getGigaChatToken(String apiKey) async {
    try {
      return await GigachatAuthService.getGigaChatToken(apiKey);
    } catch (e) {
      rethrow;
    }
  }

  /// Собрать тело запроса `POST /chat/completions` для провайдера.
  ///
  /// Формат OpenAI-совместимый, но с учётом различий провайдеров:
  /// - `tool_choice` отправляется только вместе с `tools` — OpenAI (а за ним
  ///   и OpenRouter/xAI) возвращает 400, если `tool_choice` есть без `tools`;
  /// - legacy `functions`/`function_call` — только для GigaChat: там
  ///   `function_call: auto` нужен для активации function-calling, а
  ///   `get_file_content` в `functions` — для чтения вложений;
  /// - пустая модель заменяется на `defaultModel` пресета.
  @visibleForTesting
  static Map<String, dynamic> buildRequestBody({
    required String providerId,
    required String model,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
  }) {
    final isGigaChat = providerId == 'gigachat';
    final body = <String, dynamic>{
      'model': model,
      'messages': messages,
      'stream': false,
    };

    // GigaChat требует function_call: auto для активации get_file_content
    // и function-calling. Без этого поля модель игнорирует файлы и может
    // не вызывать tools. Ставим всегда для GigaChat.
    if (isGigaChat) {
      body['function_call'] = 'auto';
      body['tool_choice'] = 'auto';
    }

    // tools и tool_choice — парой. GigaChat-3 понимает и tools
    // (OpenAI-совместимый), и functions (legacy): для GigaChat-3-Lightning
    // функции работают стабильнее, поэтому для него шлём оба формата.
    if (tools != null && tools.isNotEmpty) {
      body['tools'] = tools;
      body['tool_choice'] = 'auto';
      if (isGigaChat) {
        final functions = tools.map((t) => t['function']).toList();
        // GigaChat: если есть attachments, добавляем get_file_content
        if (_hasAttachment(messages)) {
          functions.add({'name': 'get_file_content'});
          debugPrint('[ChatService] Added get_file_content to functions (attachments present)');
        }
        body['functions'] = functions;
      }
    }

    return body;
  }

  /// Отправка сообщения на LLM-провайдер с историей
  ///
  /// [tools] — массив tool definitions для function-calling (OpenAI-совместимый формат).
  /// Если null — обычный чат без tools.
  Future<ChatApiResponse> sendMessage({
    required List<Map<String, dynamic>> messages,
    required String apiKey,
    required String model,
    required String baseUrl,
    required String providerId,
    List<Map<String, dynamic>>? tools,
  }) async {
    final cleanBaseUrl = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;

    // Определяем endpoint для чата
    final preset = builtInPresets.firstWhere(
      (p) => p.id == providerId,
      orElse: () => builtInPresets.first,
    );
    final chatEndpoint = preset.chatEndpoint ?? '/chat/completions';
    final url = '$cleanBaseUrl$chatEndpoint';

    // Если модель не задана — берём defaultModel пресета провайдера
    final effectiveModel = model.trim().isEmpty ? preset.defaultModel : model;
    final isGigaChat = providerId == 'gigachat';

    // Тело запроса в формате OpenAI (GigaChat, OpenAI, Grok, DeepSeek, OpenRouter)
    final body = buildRequestBody(
      providerId: providerId,
      model: effectiveModel,
      messages: messages,
      tools: tools,
    );

    // Формируем заголовки авторизации
    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    // GigaChat: X-Client-ID — идентификатор клиента для привязки файлов
    // (файлы, загруженные без X-Client-ID, могут не быть видны в generation)
    if (isGigaChat) {
      headers['X-Client-ID'] = _clientId;
    }

    String? token;
    switch (preset.authProtocol) {
      case AuthProtocol.bearer:
        headers['Authorization'] = 'Bearer $apiKey';
        break;
      case AuthProtocol.custom:
        // GigaChat: сначала получаем OAuth токен, потом используем Bearer
        token = await _getGigaChatToken(apiKey);
        headers['Authorization'] = 'Bearer $token';
        break;
      case AuthProtocol.none:
        break;
    }

    // Добавляем extra headers из preset
    if (preset.extraHeaders != null) {
      headers.addAll(preset.extraHeaders!);
    }

    try {
      debugPrint('[ChatService] POST $url');
      debugPrint('[ChatService] messages: ${messages.length}');
      debugPrint('[ChatService] tools: ${tools?.length ?? 0}');
      debugPrint('[ChatService] body (no token): ${_toJsonPretty(body)}');
      final response = await _dio.post(
        url,
        data: body,
        options: Options(
          headers: headers,
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 90),
        ),
      );
      debugPrint('[ChatService] LLM status: ${response.statusCode}');
      debugPrint('[ChatService] LLM response length: ${(response.data?.toString() ?? '').length}');
      if (response.data != null) {
        final respStr = response.data.toString();
        debugPrint('[ChatService] LLM response (first 500): ${respStr.length > 500 ? respStr.substring(0, 500) : respStr}');
      }

      if (response.statusCode == 200 && response.data != null) {
        return ChatApiResponse.fromJson(response.data as Map<String, dynamic>);
      }

      throw Exception('Server returned status ${response.statusCode}');
    } on DioException catch (e) {
      // Проверяем: если 404 и в сообщениях есть attachment — файл истёк
      if (e.response?.statusCode == 404 && _hasAttachment(messages)) {
        final providerName = preset.displayName;
        final attachmentId = _extractAttachmentId(messages);
        throw AttachmentExpiredException(
          providerName: providerName,
          attachmentId: attachmentId ?? 'unknown',
        );
      }
      throw _mapDioError(e);
    } catch (e) {
      throw Exception('Unknown error: $e');
    }
  }

  Exception _mapDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
        return Exception('Connection timeout. Check your internet or VPN.');
      case DioExceptionType.receiveTimeout:
        return Exception('The server took too long to respond.');
      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode;
        final detail = _extractErrorDetail(e.response?.data);

        if (statusCode == 401 || statusCode == 403) {
          // При 401 сбрасываем кэш токена — следующий запрос получит новый
          GigachatAuthService.invalidateCache();
          return Exception('Invalid API key or access denied.');
        }
        if (statusCode == 404) {
          final req = e.response?.requestOptions;
          final requestUrl = req != null ? '${req.baseUrl}${req.path}' : 'unknown';
          return Exception('404 Not Found: $requestUrl. $detail');
        }
        return Exception(detail?.toString() ?? 'Server error ($statusCode)');
      case DioExceptionType.connectionError:
        return Exception('No connection to the server. Check the URL and VPN.');
      case DioExceptionType.unknown:
        return Exception('Network error. Check your connection and VPN.');
      default:
        final message = e.message?.isNotEmpty == true ? e.message : 'Unknown network error';
        return Exception(message!);
    }
  }

  /// Достать человекочитаемое сообщение об ошибке из тела ответа провайдера.
  ///
  /// Форматы различаются:
  /// - OpenAI / Grok / OpenRouter / DeepSeek: `{"error": {"message": "..."}}`
  ///   (иногда `error` — просто строка);
  /// - GigaChat / бэкенд: `{"detail": "..."}` или `{"message": "..."}`;
  /// - иначе — как есть строкой.
  static String? _extractErrorDetail(dynamic data) {
    if (data == null) return null;
    if (data is Map) {
      final err = data['error'];
      if (err is Map && err['message'] != null) return err['message'].toString();
      if (err is String && err.isNotEmpty) return err;
      if (data['detail'] != null) return data['detail'].toString();
      if (data['message'] != null) return data['message'].toString();
      return data.toString();
    }
    return data.toString();
  }

  /// Сериализовать body в pretty JSON (без токенов в заголовках)
  static String _toJsonPretty(Map<String, dynamic> body) {
    // Копируем body и маскируем Authorization
    final safe = Map<String, dynamic>.from(body);
    try {
      return const JsonEncoder.withIndent('  ').convert(safe);
    } catch (_) {
      return body.toString();
    }
  }

  /// Проверить, есть ли в сообщениях attachment (file_id).
  static bool _hasAttachment(List<Map<String, dynamic>> messages) {
    for (final msg in messages) {
      final attachments = msg['attachments'] as List?;
      if (attachments != null && attachments.isNotEmpty) return true;
      // Claude-формат: content — массив с block type 'file'
      final content = msg['content'];
      if (content is List) {
        for (final block in content) {
          if (block is Map && block['type'] == 'file') return true;
        }
      }
    }
    return false;
  }

  /// Извлечь file_id из первого сообщения с attachment.
  /// Поддерживает:
  /// - GigaChat: {'attachments': ['file_id']} (массив строк)
  /// - OpenAI:   {'attachments': [{'file_id': '...'}]} (массив объектов)
  /// - Claude:   {'content': [{'type': 'file', 'source': {...}}]}
  static String? _extractAttachmentId(List<Map<String, dynamic>> messages) {
    for (final msg in messages) {
      final attachments = msg['attachments'] as List?;
      if (attachments != null && attachments.isNotEmpty) {
        final first = attachments.first;
        // GigaChat-формат: массив строк ['file_id']
        if (first is String) return first;
        // OpenAI-формат: [{'file_id': '...'}]
        if (first is Map<String, dynamic>) {
          return first['file_id'] as String?;
        }
      }
      // Claude-формат
      final content = msg['content'];
      if (content is List) {
        for (final block in content) {
          if (block is Map<String, dynamic> && block['type'] == 'file') {
            final source = block['source'];
            if (source is String) return source;
            if (source is Map<String, dynamic>) {
              return source['id'] as String? ?? source['source'] as String?;
            }
          }
        }
      }
    }
    return null;
  }
}
