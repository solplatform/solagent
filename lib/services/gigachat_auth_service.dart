import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

/// Сервис аутентификации GigaChat через Sber NGW.
///
/// Единственный источник OAuth-токенов для GigaChat — используется
/// и в чате (chat_service.dart), и в загрузке моделей (llm_models_service.dart).
class GigachatAuthService {
  /// Кэш токена на 23 часа.
  static CachedToken? _cachedToken;

  /// Получить OAuth-токен GigaChat (с кэшированием).
  ///
  /// [apiKey] — plain `clientId:clientSecret`.
  static Future<String> getGigaChatToken(String apiKey) async {
    // Если токен есть и не истёк — возвращаем кэшированный
    if (_cachedToken != null && !_cachedToken!.isExpired) {
      return _cachedToken!.accessToken;
    }

    final encodedKey = base64Encode(utf8.encode(apiKey));
    final httpClient = HttpClient();
    httpClient.badCertificateCallback = (cert, host, port) => true;
    final request = await httpClient.postUrl(
      Uri.parse('https://ngw.devices.sberbank.ru:9443/api/v2/oauth'),
    );
    request.headers.set('Content-Type', 'application/x-www-form-urlencoded');
    request.headers.set('Accept', 'application/json');
    request.headers.set('Authorization', 'Basic $encodedKey');
    request.headers.set('RqUID', const Uuid().v4());
    request.write('scope=GIGACHAT_API_PERS');
    final response = await request.close();
    final responseBody = await response.transform(utf8.decoder).join();
    httpClient.close();

    if (response.statusCode != 200) {
      throw Exception('Failed to get GigaChat token: ${response.statusCode}');
    }

    final data = jsonDecode(responseBody) as Map<String, dynamic>;
    final accessToken = data['access_token'] as String;
    final expiresAtRaw = data['expires_at'] as int?;

    DateTime expiresAt;
    if (expiresAtRaw != null) {
      final timestampMs = expiresAtRaw > 1000000000000
          ? expiresAtRaw
          : expiresAtRaw * 1000;
      expiresAt = DateTime.fromMillisecondsSinceEpoch(timestampMs, isUtc: true);
    } else {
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

  /// Сбросить кэш токена (при 401).
  static void invalidateCache() {
    _cachedToken = null;
  }
}

/// Кэшированный OAuth-токен.
class CachedToken {
  final String accessToken;
  final DateTime expiresAt;

  const CachedToken({required this.accessToken, required this.expiresAt});

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}
