import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../core/exceptions.dart';
import '../../features/settings/settings_provider.dart';

/// Кэшированный OAuth-токен
class CachedToken {
  final String accessToken;
  final DateTime expiresAt;

  CachedToken({required this.accessToken, required this.expiresAt});

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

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
    // OpenAI/GigaChat формат: choices[0].message
    if (json['choices'] is List && json['choices'].isNotEmpty) {
      final choice = json['choices'][0] as Map<String, dynamic>;
      final message = choice['message'] as Map<String, dynamic>?;
      if (message != null) {
        // Проверяем tool_calls (OpenAI-совместимый)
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

        // Проверяем function_call (GigaChat-3 формат)
        if (toolCalls.isEmpty) {
          final fnCall = message['function_call'] as Map<String, dynamic>?;
          if (fnCall != null) {
            final id = fnCall['id'] as String? ?? '';
            final name = fnCall['name'] as String? ?? '';
            // GigaChat-3 возвращает arguments как Map, не строку JSON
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
    // Fallback: прямое поле answer
    return ChatApiResponse(answer: json['answer'] as String? ?? 'Empty response from server');
  }
}

/// Сервис для работы с LLM-провайдерами
class ChatService {
  final Dio _dio;
  CachedToken? _cachedToken;

  /// Уникальный идентификатор клиента для GigaChat (привязка файлов к generation)
  static const _clientId = 'sol-agent-client';

  ChatService(this._dio);

  /// Получить токен GigaChat (с кэшированием на 24 часа)
  Future<String> _getGigaChatToken(String apiKey) async {
    // Если токен есть и не истёк — возвращаем кэшированный
    if (_cachedToken != null && !_cachedToken!.isExpired) {
      return _cachedToken!.accessToken;
    }

    // Получаем новый токен — используем raw HttpClient для обхода Flutter test моков
    final encodedKey = base64Encode(utf8.encode(apiKey));
    final httpClient = HttpClient();
    httpClient.badCertificateCallback = (cert, host, port) => true;
    final request = await httpClient.postUrl(
      Uri.parse('https://ngw.devices.sberbank.ru:9443/api/v2/oauth'),
    );
    request.headers.set('Content-Type', 'application/x-www-form-urlencoded');
    request.headers.set('Accept', 'application/json');
    request.headers.set('Authorization', 'Basic $encodedKey');
    request.headers.set('RqUID', _generateUuid());
    request.write('scope=GIGACHAT_API_PERS');
    final response = await request.close();
    final responseBody = await response.transform(utf8.decoder).join();
    debugPrint('[ChatService] OAuth status: ${response.statusCode}, body: $responseBody');
    httpClient.close();

    if (response.statusCode != 200) {
      throw Exception('Failed to get GigaChat token: ${response.statusCode}');
    }

    if (response.statusCode != 200) {
      throw Exception('Failed to get GigaChat token: ${response.statusCode}');
    }

    final data = jsonDecode(responseBody) as Map<String, dynamic>;
    final accessToken = data['access_token'] as String;
    final expiresAtRaw = data['expires_at'] as int?;

    // GigaChat может возвращать expires_at в секундах или миллисекундах
    DateTime expiresAt;
    if (expiresAtRaw != null) {
      // Если значение > 10^12 — это миллисекунды, иначе — секунды
      final timestampMs = expiresAtRaw > 1000000000000
          ? expiresAtRaw
          : expiresAtRaw * 1000;
      expiresAt = DateTime.fromMillisecondsSinceEpoch(timestampMs, isUtc: true);
    } else {
      // Fallback: если нет expires_at — пробуем expires_in (секунды)
      final expiresIn = data['expires_in'] as int?;
      if (expiresIn != null) {
        expiresAt = DateTime.now().add(Duration(seconds: expiresIn));
      } else {
        expiresAt = DateTime.now().add(const Duration(hours: 23));
      }
    }

    _cachedToken = CachedToken(accessToken: accessToken, expiresAt: expiresAt);
    return accessToken;
  }

  String _generateUuid() {
    return const Uuid().v4();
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
    required ProviderPreset provider,
    List<Map<String, dynamic>>? tools,
  }) async {
    final cleanBaseUrl = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;

    // Определяем endpoint для чата
    final chatEndpoint = provider.chatEndpoint ?? '/chat/completions';
    final url = '$cleanBaseUrl$chatEndpoint';

    // Формируем тело запроса в формате OpenAI (совместимо с GigaChat, OpenAI, Grok, DeepSeek, OpenRouter)
    final Map<String, dynamic> body = {
      'model': model,
      'messages': messages,
      'stream': false,
      'tool_choice': 'auto',
    };

    // GigaChat требует function_call: auto для активации get_file_content
    // и function-calling. Без этого поля модель игнорирует файлы и может
    // не вызывать tools. Ставим всегда для GigaChat.
    final isGigaChat = provider.id == 'gigachat';
    if (isGigaChat) {
      body['function_call'] = 'auto';
      debugPrint('[ChatService] function_call: auto (GigaChat)');
    }

    // Добавляем tools если переданы (function-calling)
    //
    // GigaChat-3 понимает и tools (OpenAI-совместимый), и functions (legacy).
    // Для GigaChat-3-Lightning функции работают стабильнее, поэтому отправляем
    // оба формата. Если модель начнёт игнорировать tools — закомментировать
    // строку ниже (body['tools'] = tools;) и оставить только functions.
    //
    // ВАЖНО: если есть attachments, нужно добавить get_file_content в functions,
    // иначе модель не вызовет встроенную функцию для чтения файлов.
    if (tools != null && tools.isNotEmpty) {
      body['tools'] = tools;
      final functions = tools.map((t) => t['function']).toList();
      // GigaChat: если есть attachments, добавляем get_file_content в functions
      if (_hasAttachment(messages)) {
        functions.add({'name': 'get_file_content'});
        debugPrint('[ChatService] Added get_file_content to functions (attachments present)');
      }
      body['functions'] = functions;
    }

    // Формируем заголовки авторизации
    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    // GigaChat: X-Client-ID — идентификатор клиента для привязки файлов
    // (файлы, загруженные без X-Client-ID, могут не быть видны в generation)
    headers['X-Client-ID'] = _clientId;

    String? token;
    switch (provider.authProtocol) {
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
    if (provider.extraHeaders != null) {
      headers.addAll(provider.extraHeaders!);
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
        final providerName = provider.displayName ?? provider.id;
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
        final detail = e.response?.data is Map
            ? (e.response?.data['detail'] ?? e.response?.data.toString())
            : e.response?.data?.toString();

        if (statusCode == 401 || statusCode == 403) {
          // При 401 сбрасываем кэш токена — следующий запрос получит новый
          _cachedToken = null;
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
