import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show BuildContext;

import '../../features/settings/settings_provider.dart';
import '../../l10n/app_localizations.dart';
import 'gigachat_auth_service.dart';

/// Сервис для загрузки списка моделей из API различных LLM-провайдеров.
///
/// Использует preset.baseUrl + preset.modelsEndpoint — без хардкода.
/// OAuth GigaChat — через GigachatAuthService (единый источник).
class LlmModelsService {
  // Static context for localization lookup without BuildContext
  static BuildContext? _localizationContext;

  /// Set the localization context for static localization lookup.
  static void setLocalizationContext(BuildContext context) {
    _localizationContext = context;
  }

  static AppLocalizations get _l10n {
    final ctx = _localizationContext;
    assert(
      ctx != null,
      'LlmModelsService.setLocalizationContext() must be called before '
      'using any LlmModelsService methods.',
    );
    return AppLocalizations.of(ctx!);
  }

  /// Загрузить список ID моделей из API провайдера.
  ///
  /// Параметры:
  /// - [providerId] — идентификатор провайдера
  /// - [apiKey] — API-ключ (для GigaChat — clientId:clientSecret, для остальных — токен)
  ///
  /// Возвращает список ID моделей.
  /// Бросает [Exception] с понятным сообщением при ошибке.
  static Future<List<String>> fetchModels({
    required String providerId,
    required String apiKey,
  }) async {
    debugPrint('[LlmModelsService] fetchModels START: providerId=$providerId, apiKeyLen=${apiKey.length}');

    final preset = builtInPresets.firstWhere(
      (p) => p.id == providerId,
      orElse: () => builtInPresets.first,
    );
    debugPrint('[LlmModelsService] preset: ${preset.displayName}, baseUrl=${preset.baseUrl}, modelsEndpoint=${preset.modelsEndpoint}');

    switch (providerId) {
      case 'gigachat':
        return _fetchWithAuth(preset, apiKey, _authTypeOAuth);
      case 'openrouter':
        return _fetchWithAuth(preset, '', _authTypeNone);
      default:
        return _fetchWithAuth(preset, apiKey, _authTypeBearer);
    }
  }

  static const int _authTypeBearer = 1;
  static const int _authTypeOAuth = 2;
  static const int _authTypeNone = 0;

  static Future<List<String>> _fetchWithAuth(
    ProviderPreset preset,
    String apiKey,
    int authType,
  ) async {
    final dio = _createDio();

    String? authToken;
    if (authType == _authTypeOAuth) {
      try {
        authToken = await GigachatAuthService.getGigaChatToken(apiKey);
      } catch (e) {
        throw Exception('GigaChat OAuth failed: $e');
      }
    }

    final cleanBaseUrl = preset.baseUrl.endsWith('/')
        ? preset.baseUrl.substring(0, preset.baseUrl.length - 1)
        : preset.baseUrl;
    final url = '$cleanBaseUrl${preset.modelsEndpoint ?? '/models'}';

    try {
      final response = await dio.get(
        url,
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            if (authToken != null) 'Authorization': 'Bearer $authToken',
            if (authType == _authTypeBearer && apiKey.isNotEmpty)
              'Authorization': 'Bearer $apiKey',
            ...?preset.extraHeaders,
          },
          responseType: ResponseType.json,
        ),
      );

      return _parseModelsResponse(response.data);
    } on DioException catch (e) {
      debugPrint('[LlmModelsService] DioException: ${e.type} statusCode=${e.response?.statusCode} message=${e.message}');
      _throwFriendlyError(e, preset.baseUrl);
    } catch (e, st) {
      debugPrint('[LlmModelsService] Unexpected error: $e');
      debugPrint('[LlmModelsService] Stack trace: $st');
      rethrow;
    }
  }

  static List<String> _parseModelsResponse(dynamic data) {
    if (data is! Map<String, dynamic> || data['data'] is! List) {
      throw Exception(_l10n.modelsUnexpectedFormat);
    }

    final list = data['data'] as List;
    return list
        .whereType<Map<String, dynamic>>()
        .map((e) => e['id'] as String?)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList();
  }

  static Never _throwFriendlyError(DioException e, String endpoint) {
    final code = e.response?.statusCode;
    switch (code) {
      case 401:
      case 403:
        throw Exception(_l10n.modelsAccessDenied(endpoint));
      case 404:
        throw Exception(_l10n.modelsEndpointNotFound(endpoint));
      case 429:
        throw Exception(_l10n.modelsTooManyRequests(endpoint));
      default:
        if (e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout) {
          throw Exception(_l10n.modelsConnectionFailed(endpoint));
        }
        throw Exception(_l10n.modelsRequestError(endpoint, e.message ?? e.type.toString()));
    }
  }

  static Dio _createDio() {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 90),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    (dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
      final client = HttpClient();

      client.badCertificateCallback = (X509Certificate cert, String host, int port) {
        const allowedHosts = [
          'api.giga.chat',
          'gigachat.devices.sberbank.ru',
          'ngw.devices.sberbank.ru',
          'developers.sber.ru',
          'giga.chat',
        ];

        return allowedHosts.any((allowed) => host.contains(allowed));
      };

      return client;
    };

    return dio;
  }
}
