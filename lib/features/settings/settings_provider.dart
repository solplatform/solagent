import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ключи для хранения настроек
class SettingsKeys {
  static const String themeMode = 'theme_mode';
  static const String locale = 'locale';
}

/// Протокол авторизации
enum AuthProtocol {
  bearer, // Authorization: Bearer <key>
  custom, // Authorization: <key>
  none,   // без заголовка
}

/// Immutable preset провайдера
class ProviderPreset {
  final String id;
  final String displayName;
  final String defaultModel;
  final String baseUrl;
  final AuthProtocol authProtocol;
  final bool verified;
  final String? modelsEndpoint;
  final String? chatEndpoint;
  final Map<String, String>? extraHeaders;
  final List<String>? availableModels;
  final bool requiresApiKeyForModels;

  const ProviderPreset({
    required this.id,
    required this.displayName,
    required this.defaultModel,
    required this.baseUrl,
    this.authProtocol = AuthProtocol.bearer,
    this.verified = false,
    this.modelsEndpoint,
    this.chatEndpoint,
    this.extraHeaders,
    this.availableModels,
    this.requiresApiKeyForModels = false,
  });

  ProviderPreset copyWith({
    String? id,
    String? displayName,
    String? defaultModel,
    String? baseUrl,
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
  ProviderPreset(
    id: 'gigachat',
    displayName: 'GigaChat (Sber)',
    defaultModel: 'GigaChat-2-Max',
    baseUrl: 'https://api.giga.chat/v1',
    authProtocol: AuthProtocol.custom,
    verified: true,
    modelsEndpoint: '/models',
    chatEndpoint: '/chat/completions',
  ),
  ProviderPreset(
    id: 'openai',
    displayName: 'OpenAI',
    defaultModel: 'gpt-4o',
    baseUrl: 'https://api.openai.com/v1',
    authProtocol: AuthProtocol.bearer,
    verified: false,
    modelsEndpoint: '/models',
    chatEndpoint: '/chat/completions',
  ),
  ProviderPreset(
    id: 'deepseek',
    displayName: 'DeepSeek',
    defaultModel: 'deepseek-chat',
    baseUrl: 'https://api.deepseek.com',
    authProtocol: AuthProtocol.bearer,
    verified: false,
    modelsEndpoint: '/models',
    chatEndpoint: '/chat/completions',
  ),
  ProviderPreset(
    id: 'grok',
    displayName: 'Grok (xAI)',
    // Актуальная модель и base URL по докам xAI (chat/completions у них
    // legacy, но поддерживается; /models отдаёт список, auth — Bearer).
    defaultModel: 'grok-4.7',
    baseUrl: 'https://api.grok.com/v1',
    authProtocol: AuthProtocol.bearer,
    verified: false,
    modelsEndpoint: '/models',
    chatEndpoint: '/chat/completions',
  ),
  ProviderPreset(
    id: 'openrouter',
    displayName: 'OpenRouter',
    defaultModel: 'openai/gpt-4o',
    baseUrl: 'https://openrouter.ai/api/v1',
    authProtocol: AuthProtocol.bearer,
    verified: false,
    modelsEndpoint: '/models',
    chatEndpoint: '/chat/completions',
  ),
];

/// Модель настроек — только UI-настройки
class Settings {
  final ThemeMode themeMode;
  final Locale locale;

  Settings({
    this.themeMode = ThemeMode.system,
    this.locale = const Locale('en'),
  });

  Settings copyWith({
    ThemeMode? themeMode,
    Locale? locale,
  }) {
    return Settings(
      themeMode: themeMode ?? this.themeMode,
      locale: locale ?? this.locale,
    );
  }
}

/// Нотифайер для управления настройками
class SettingsNotifier extends StateNotifier<Settings> {
  SettingsNotifier(Ref ref) : super(Settings()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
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
      state = Settings(
        themeMode: themeMode,
        locale: locale,
      );
    } catch (e) {
      debugPrint('Error loading settings: $e');
    }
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

  static String get effectiveBackendUrl {
    return kDebugMode ? 'https://dev.solplatform.pro' : 'https://api.solplatform.pro';
  }
}

/// Провайдер для настроек приложения
final settingsProvider = StateNotifierProvider<SettingsNotifier, Settings>(
  (ref) => SettingsNotifier(ref),
);
