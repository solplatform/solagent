import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/network/api_provider.dart';
import '../../core/network/secure_storage_provider.dart';

/// Ключи для хранения настроек
class SettingsKeys {
  static const String apiKey = 'api_key';
  static const String model = 'model';
  static const String baseUrl = 'base_url';
  static const String providerId = 'provider_id';
  static const String domain = 'domain';
  static const String useRetrieval = 'use_retrieval';
  static const String themeMode = 'theme_mode';
  static const String locale = 'locale';
}

/// Протокол авторизации
enum AuthProtocol {
  bearer, // Authorization: Bearer <key>
  custom, // Authorization: <key>
  none,   // без заголовка
}

/// Схема API
enum ApiScheme {
  openai,     // OpenAI-compatible
  gigachat,   // GigaChat-specific
  deepseek,   // DeepSeek
  grok,       // xAI Grok
  openrouter, // OpenRouter
  custom,     // произвольная
}

/// Immutable preset провайдера
class ProviderPreset {
  final String id;
  final String displayName;
  final String defaultModel;
  final String baseUrl;
  final ApiScheme apiScheme;
  final AuthProtocol authProtocol;
  final bool verified;
  final String? modelsEndpoint;
  final String? chatEndpoint;
  final Map<String, String>? extraHeaders;
  final List<String>? availableModels; // хардкод для провайдеров без API (например GigaChat)
  final bool requiresApiKeyForModels; // нужен ли ключ для получения списка моделей

  const ProviderPreset({
    required this.id,
    required this.displayName,
    required this.defaultModel,
    required this.baseUrl,
    this.apiScheme = ApiScheme.openai,
    this.authProtocol = AuthProtocol.bearer,
    this.verified = false,
    this.modelsEndpoint,
    this.chatEndpoint,
    this.extraHeaders,
    this.availableModels, // null = динамический fetch из API
    this.requiresApiKeyForModels = false,
  });

  ProviderPreset copyWith({
    String? id,
    String? displayName,
    String? defaultModel,
    String? baseUrl,
    ApiScheme? apiScheme,
    AuthProtocol? authProtocol,
    bool? verified,
    String? modelsEndpoint,
    String? chatEndpoint,
    Map<String, String>? extraHeaders,
    List<String>? availableModels,
  }) {
    return ProviderPreset(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      defaultModel: defaultModel ?? this.defaultModel,
      baseUrl: baseUrl ?? this.baseUrl,
      apiScheme: apiScheme ?? this.apiScheme,
      authProtocol: authProtocol ?? this.authProtocol,
      verified: verified ?? this.verified,
      modelsEndpoint: modelsEndpoint ?? this.modelsEndpoint,
      chatEndpoint: chatEndpoint ?? this.chatEndpoint,
      extraHeaders: extraHeaders ?? this.extraHeaders,
      availableModels: availableModels ?? this.availableModels,
    );
  }
}

/// Встроенные провайдеры
const builtInPresets = <ProviderPreset>[
  // === GigaChat (Sber) ===
  ProviderPreset(
    id: 'gigachat',
    displayName: 'GigaChat (Sber)',
    defaultModel: 'GigaChat-2-Max',
    baseUrl: 'https://api.giga.chat/v1',
    apiScheme: ApiScheme.gigachat,
    authProtocol: AuthProtocol.custom,
    verified: true,
    modelsEndpoint: '/models',
    chatEndpoint: '/chat/completions',
  ),

  // === OpenAI ===
  ProviderPreset(
    id: 'openai',
    displayName: 'OpenAI',
    defaultModel: 'gpt-4o',
    baseUrl: 'https://api.openai.com/v1',
    apiScheme: ApiScheme.openai,
    authProtocol: AuthProtocol.bearer,
    verified: false,
    modelsEndpoint: '/models',
    chatEndpoint: '/chat/completions',
  ),

  // === DeepSeek ===
  ProviderPreset(
    id: 'deepseek',
    displayName: 'DeepSeek',
    defaultModel: 'deepseek-chat',
    baseUrl: 'https://api.deepseek.com',
    apiScheme: ApiScheme.deepseek,
    authProtocol: AuthProtocol.bearer,
    verified: false,
    modelsEndpoint: '/models',
    chatEndpoint: '/chat/completions',
  ),

  // === Grok (xAI) ===
  ProviderPreset(
    id: 'grok',
    displayName: 'Grok (xAI)',
    defaultModel: 'grok-3',
    baseUrl: 'https://api.x.ai/v1',
    apiScheme: ApiScheme.grok,
    authProtocol: AuthProtocol.bearer,
    verified: false,
    modelsEndpoint: '/models',
    chatEndpoint: '/chat/completions',
  ),

  // === OpenRouter ===
  ProviderPreset(
    id: 'openrouter',
    displayName: 'OpenRouter',
    defaultModel: 'openai/gpt-4o',
    baseUrl: 'https://openrouter.ai/api/v1',
    apiScheme: ApiScheme.openrouter,
    authProtocol: AuthProtocol.bearer,
    verified: false,
    modelsEndpoint: '/models',
    chatEndpoint: '/chat/completions', // важно: без /v1
  ),
];

/// Провайдер для настроек приложения
final settingsProvider = StateNotifierProvider<SettingsNotifier, Settings>(
  (ref) => SettingsNotifier(ref),
);

/// Модель настроек
class Settings {
  final String apiKey;
  final ProviderPreset provider;
  final String model;
  final String baseUrl;
  final String domain;
  final bool useRetrieval;
  final ThemeMode themeMode;
  final Locale locale;
  final List<String> models;
  final bool modelsLoading;
  final bool modelsLoadFailed;
  final String? oauthError; // детальная ошибка OAuth для GigaChat

  Settings({
    this.apiKey = '',
    ProviderPreset? provider,
    this.model = 'GigaChat-2-Max',
    String? baseUrl,
    this.domain = 'flexisip',
    this.useRetrieval = true,
    this.themeMode = ThemeMode.system,
    this.locale = const Locale('en'),
    this.models = const [],
    this.modelsLoading = false,
    this.modelsLoadFailed = false,
    this.oauthError,
  }) : provider = provider ?? builtInPresets[0],
        baseUrl = baseUrl ?? builtInPresets[0].baseUrl;

  Settings copyWith({
    String? apiKey,
    ProviderPreset? provider,
    String? model,
    String? baseUrl,
    String? domain,
    bool? useRetrieval,
    ThemeMode? themeMode,
    Locale? locale,
    List<String>? models,
    bool? modelsLoading,
    bool? modelsLoadFailed,
    String? oauthError,
  }) {
    return Settings(
      apiKey: apiKey ?? this.apiKey,
      provider: provider ?? this.provider,
      model: model ?? this.model,
      baseUrl: baseUrl ?? this.baseUrl,
      domain: domain ?? this.domain,
      useRetrieval: useRetrieval ?? this.useRetrieval,
      themeMode: themeMode ?? this.themeMode,
      locale: locale ?? this.locale,
      models: models ?? this.models,
      modelsLoading: modelsLoading ?? this.modelsLoading,
      modelsLoadFailed: modelsLoadFailed ?? this.modelsLoadFailed,
      oauthError: oauthError ?? this.oauthError,
    );
  }

  /// Проверка: API настроен
  bool get isConfigured => apiKey.trim().isNotEmpty && baseUrl.trim().isNotEmpty;
}

/// Нотифайер для управления настройками
class SettingsNotifier extends StateNotifier<Settings> {
  SettingsNotifier(this._ref) : super(Settings()) {
    _load();
  }

  final Ref _ref;

  /// Сохранить provider в SharedPreferences
  Future<void> _saveProvider(ProviderPreset provider) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(SettingsKeys.providerId, provider.id);
    await prefs.setString(SettingsKeys.baseUrl, provider.baseUrl);
  }

  /// Получить secure storage из провайдера (можно переопределить в тестах)
  ISecureStorage get _storage => _ref.read(secureStorageProvider);

  /// Загрузка всех настроек
  Future<void> _load() async {
    try {
      final apiKey = await _storage.read(key: SettingsKeys.apiKey) ?? '';

      final prefs = await SharedPreferences.getInstance();
      final model = prefs.getString(SettingsKeys.model) ?? 'GigaChat';
      final providerId = prefs.getString(SettingsKeys.providerId) ?? 'gigachat';
      final domain = prefs.getString(SettingsKeys.domain) ?? 'flexisip';
      final useRetrievalStr = prefs.getString(SettingsKeys.useRetrieval);
      final useRetrieval = useRetrievalStr == 'true';
      final themeModeStr = prefs.getString(SettingsKeys.themeMode) ?? 'system';
      final localeStr = prefs.getString(SettingsKeys.locale) ?? 'en';

      ThemeMode themeMode;
      switch (themeModeStr) {
        case 'light': themeMode = ThemeMode.light; break;
        case 'dark': themeMode = ThemeMode.dark; break;
        case 'system':
        default: themeMode = ThemeMode.system;
      }

      final locale = Locale(localeStr);

      // Определяем провайдер по ID
      final provider = builtInPresets.firstWhere(
        (p) => p.id == providerId,
        orElse: () => builtInPresets[0],
      );

      state = Settings(
        apiKey: apiKey,
        provider: provider,
        model: model,
        baseUrl: provider.baseUrl,
        domain: domain,
        useRetrieval: useRetrieval,
        themeMode: themeMode,
        locale: locale,
        models: [provider.defaultModel],
      );
    } catch (e) {
      debugPrint('Error loading settings: $e');
    }
  }

  /// Сохранение API Key в secure storage
  Future<void> _saveApiKey(String key) async {
    await _storage.write(key: SettingsKeys.apiKey, value: key);
  }

  /// Сохранение остальных настроек
  Future<void> _saveSettings(String model, String domain, bool useRetrieval, String themeMode, String locale) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(SettingsKeys.model, model);
    await prefs.setString(SettingsKeys.domain, domain);
    await prefs.setString(SettingsKeys.useRetrieval, useRetrieval ? 'true' : 'false');
    await prefs.setString(SettingsKeys.themeMode, themeMode);
    await prefs.setString(SettingsKeys.locale, locale);
  }

  /// Сохранение всех настроек
  Future<void> saveSettings({
    required String apiKey,
    required ProviderPreset provider,
    required String model,
    required String domain,
    required bool useRetrieval,
    required ThemeMode themeMode,
    required Locale locale,
  }) async {
    if (apiKey.trim().isEmpty && state.apiKey.trim().isEmpty) {
      throw const FormatException('API Key cannot be empty');
    }

    try {
      await _saveApiKey(apiKey.trim());
      await _saveProvider(provider);
      final themeModeStr = _themeModeToString(themeMode);
      final localeStr = locale.languageCode;
      await _saveSettings(model.trim(), domain.trim(), useRetrieval, themeModeStr, localeStr);

      state = Settings(
        apiKey: apiKey.trim(),
        provider: provider,
        model: model.trim(),
        baseUrl: provider.baseUrl,
        domain: domain.trim(),
        useRetrieval: useRetrieval,
        themeMode: themeMode,
        locale: locale,
      );
    } catch (e) {
      debugPrint('Error saving settings: $e');
      rethrow;
    }
  }

  /// Вызывается при смене провайдера
  Future<void> fetchAndSetProvider(ProviderPreset preset, {String? apiKey}) async {
    final currentApiKey = apiKey ?? state.apiKey;

    // 1. Сразу переключаем провайдера и ставим дефолтную модель
    state = state.copyWith(
      provider: preset,
      model: preset.defaultModel,
      baseUrl: preset.baseUrl,
      apiKey: currentApiKey,
      models: [preset.defaultModel],
      modelsLoading: true,
      modelsLoadFailed: false,
    );

    // Сохраняем provider сразу (он меняется при выборе)
    // Убрано: await _saveProvider(preset); — провайдер сохраняется только при Save

    // 2. Все провайдеры — идём в /models (кроме кастомных)
    try {
      final models = await _fetchModels(preset, currentApiKey);

      // Гарантируем, что defaultModel всегда есть в списке
      final unique = <String>{
        preset.defaultModel,
        ...models,
      }.toList();

      state = state.copyWith(
        models: unique,
        modelsLoading: false,
        modelsLoadFailed: false,
        oauthError: null,
        // если текущая модель исчезла — откатываемся на default
        model: unique.contains(state.model) ? state.model : preset.defaultModel,
      );
    } catch (e) {
      // Fallback: только defaultModel + флаг ошибки
      final errorMsg = e.toString();
      state = state.copyWith(
        models: [preset.defaultModel],
        modelsLoading: false,
        modelsLoadFailed: true,
        oauthError: errorMsg,
        model: preset.defaultModel,
      );
    }
  }

  Future<List<String>> _fetchModels(ProviderPreset preset, String? apiKey) async {
    if (apiKey == null || apiKey.isEmpty) {
      throw Exception('API key is required');
    }

    final dio = _ref.read(dioProvider);
    String? authToken;
    String? oauthError;

    // Для GigaChat нужен OAuth-токен
    if (preset.id == 'gigachat') {
      final (token, error) = await _getGigaChatToken(dio, apiKey);
      authToken = token;
      oauthError = error;
    }

    // Если OAuth не удался — выбрасываем ошибку с деталями
    if (oauthError != null) {
      throw Exception('GigaChat OAuth failed: $oauthError');
    }

    // Собираем URL из preset или fallback
    final String url;
    final baseUrl = preset.baseUrl;
    final modelsEndpoint = preset.modelsEndpoint ?? '/models';

    final cleanBaseUrl = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    url = '$cleanBaseUrl$modelsEndpoint';

    final response = await dio.get(
      url,
      options: Options(
        headers: {
          'Authorization': authToken != null
              ? 'Bearer $authToken'
              : 'Bearer $apiKey',
          'Content-Type': 'application/json',
          ...?preset.extraHeaders,
        },
      ),
    );

    final data = response.data;
    if (data is! Map || data['data'] is! List) {
      throw Exception('Unexpected response format: ${response.data}');
    }

    final List list = data['data'];
    return list
        .whereType<Map>()
        .map((e) => e['id'] as String?)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList();
  }

  /// Получить OAuth-токен GigaChat (внутри SettingsNotifier)
  /// Возвращает (token, error) — если ошибка, token = null
  Future<(String? token, String? error)> _getGigaChatToken(Dio dio, String apiKey) async {
    // apiKey — это plain "clientId:clientSecret"
    // Basic auth требует base64("clientId:clientSecret")
    final String base64Key = base64Encode(utf8.encode(apiKey));
    final String authHeader = 'Basic $base64Key';

    // Логирование в файл для отладки (debugPrint не работает в flutter run -d linux)
    final logFile = File('/tmp/gigachat_debug.log');
    void log(String msg) {
      try {
        logFile.writeAsStringSync('$msg\n', mode: FileMode.append);
      } catch (_) {}
      debugPrint(msg);
    }
    log('\n=== GigaChat OAuth ===');
    log('apiKey (plain) length: ${apiKey.length}');
    log('apiKey (plain) first 40: ${apiKey.length > 40 ? apiKey.substring(0, 40) : apiKey}');
    log('base64Key length: ${base64Key.length}');
    log('base64Key first 40: ${base64Key.length > 40 ? base64Key.substring(0, 40) : base64Key}');
    log('authHeader: $authHeader');

    try {
      final response = await dio.post(
        'https://ngw.devices.sberbank.ru:9443/api/v2/oauth',
        data: 'scope=GIGACHAT_API_PERS',
        options: Options(
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
            'Authorization': authHeader,
            'RqUID': const Uuid().v4(),
          },
          responseType: ResponseType.json,
        ),
      );

      log('Status: ${response.statusCode}');
      log('Data: ${response.data}');

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        final token = data['access_token'] as String?;
        log('Token: ${token?.substring(0, 40)}...');
        return (token, null);
      } else {
        final err = 'HTTP ${response.statusCode}: ${response.data}';
        log('FAIL: $err');
        return (null, err);
      }
    } on DioException catch (e) {
      final err = 'DioException: ${e.message} | Status: ${e.response?.statusCode} | Data: ${e.response?.data}';
      log('DioException: $err');
      return (null, err);
    } catch (e) {
      final err = 'Error: $e';
      log(err);
      return (null, err);
    }
  }

  /// Сменить модель (вызывается при выборе в дропдауне)
  void setModel(String model) {
    state = state.copyWith(model: model);
  }

  /// Проверка соединения с SolAgent-бэкендом
  Future<bool> testConnection() async {
    try {
      final client = Dio(BaseOptions(
        baseUrl: effectiveBackendUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
      ));

      await client.get('/api/health');
      return true;
    } catch (e) {
      debugPrint('Connection test failed: $e');
      return false;
    }
  }

  /// Effective backend URL — определяется автоматически по режиму сборки.
  ///
  /// kDebugMode   → https://dev.solplatform.pro  (разработка)
  /// kReleaseMode → https://api.solplatform.pro  (продакшн)
  static String get effectiveBackendUrl {
    if (kDebugMode) {
      return 'https://dev.solplatform.pro';
    }
    return 'https://api.solplatform.pro';
  }

  String _themeModeToString(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light: return 'light';
      case ThemeMode.dark: return 'dark';
      case ThemeMode.system: return 'system';
    }
  }
}
