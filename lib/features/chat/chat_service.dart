import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../../features/settings/settings_provider.dart';

/// Кэшированный OAuth-токен
class CachedToken {
  final String accessToken;
  final DateTime expiresAt;

  CachedToken({required this.accessToken, required this.expiresAt});

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

/// Ответ от LLM-провайдера
class ChatApiResponse {
  final String answer;

  ChatApiResponse({required this.answer});

  /// Парсит ответ OpenAI-совместимого API (GigaChat, OpenAI, Grok, DeepSeek, OpenRouter)
  factory ChatApiResponse.fromJson(Map<String, dynamic> json) {
    // OpenAI/GigaChat формат: choices[0].message.content
    if (json['choices'] is List && json['choices'].isNotEmpty) {
      final choice = json['choices'][0] as Map<String, dynamic>;
      final message = choice['message'] as Map<String, dynamic>?;
      if (message != null && message['content'] != null) {
        return ChatApiResponse(answer: message['content'] as String);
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

  ChatService(this._dio);

  /// Получить токен GigaChat (с кэшированием на 24 часа)
  Future<String> _getGigaChatToken(String apiKey) async {
    // Если токен есть и не истёк — возвращаем кэшированный
    if (_cachedToken != null && !_cachedToken!.isExpired) {
      return _cachedToken!.accessToken;
    }

    // Получаем новый токен
    final response = await _dio.post(
      'https://ngw.devices.sberbank.ru:9443/api/v2/oauth',
      data: 'scope=GIGACHAT_API_PERS',
      options: Options(
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'Accept': 'application/json',
          'Authorization': 'Basic ${base64Encode(utf8.encode(apiKey))}',
          'RqUID': _generateUuid(),
        },
        responseType: ResponseType.json,
      ),
    );

    if (response.statusCode == 200 && response.data != null) {
      final data = response.data as Map<String, dynamic>;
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

    throw Exception('Failed to get GigaChat token: ${response.statusCode}');
  }

  String _generateUuid() {
    return const Uuid().v4();
  }

  /// Отправка сообщения на LLM-провайдер с историей
  Future<ChatApiResponse> sendMessage({
    required List<Map<String, String>> messages,
    required String apiKey,
    required String model,
    required String baseUrl,
    required ProviderPreset provider,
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
    };

    // Формируем заголовки авторизации
    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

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
      final response = await _dio.post(
        url,
        data: body,
        options: Options(
          headers: headers,
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 90),
        ),
      );

      if (response.statusCode == 200 && response.data != null) {
        return ChatApiResponse.fromJson(response.data as Map<String, dynamic>);
      }

      throw Exception('Server returned status ${response.statusCode}');
    } on DioException catch (e) {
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
}
