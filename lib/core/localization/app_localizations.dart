import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Делегат локализации для загрузки JSON-файлов переводов
class AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return ['en', 'ru'].contains(locale.languageCode);
  }

  @override
  Future<AppLocalizations> load(Locale locale) async {
    final localization = AppLocalizations(locale);
    await localization.load();
    return localization;
  }

  @override
  bool shouldReload(AppLocalizationsDelegate old) => false;
}

/// Класс локализации с методами доступа к переводам
class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  /// Статический метод для получения локализации из BuildContext
  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  /// Загружает переводы из JSON-файла
  late final Map<String, String> _strings;

  Future<void> load() async {
    final String fileName = 'assets/translations/${locale.languageCode}.json';
    try {
      final String jsonString = await rootBundle.loadString(fileName);
      final Map<String, dynamic> jsonMap = json.decode(jsonString) as Map<String, dynamic>;
      _strings = jsonMap.map((key, value) => MapEntry(key, value as String));
    } catch (e) {
      debugPrint('Ошибка загрузки локализации для $locale: $e');
      // Fallback на английский
      final String jsonString = await rootBundle.loadString('assets/translations/en.json');
      final Map<String, dynamic> jsonMap = json.decode(jsonString) as Map<String, dynamic>;
      _strings = jsonMap.map((key, value) => MapEntry(key, value as String));
    }
  }

  /// Получить перевод по ключу
  String get(String key) {
    return _strings[key] ?? key;
  }

  // ========== Экран настроек ==========

  String get settings => get('settings');
  String get api_configuration => get('api_configuration');
  String get app_preferences => get('app_preferences');
  String get configure_first => get('configure_first');
  String get api_key => get('api_key');
  String get model => get('model');
  String get model_hint => get('model_hint');
  String get domain => get('domain');
  String get domain_hint => get('domain_hint');
  String get save => get('save');
  String get test_connection => get('test_connection');
  String get go_to_chat => get('go_to_chat');
  String get chat_unavailable => get('chat_unavailable');
  String get saved => get('saved');
  String get connection_ok => get('connection_ok');
  String get connection_failed => get('connection_failed');
  String get invalid_api_key => get('invalid_api_key');
  String get vpn_warning => get('vpn_warning');
  String get copy => get('copy');
  String get copied_to_clipboard => get('copied_to_clipboard');
  String get attach_file => get('attach_file');
  String get attached_file => get('attached_file');
  String get file_read_error => get('file_read_error');
  String get file_type_not_supported => get('file_type_not_supported');
  String get api_configured => get('api_configured');
  String get api_not_configured => get('api_not_configured');
  String get ready_to_chat => get('ready_to_chat');

  // ========== Экран чата ==========

  String get chat => get('chat');
  String get send => get('send');
  String get enter_message => get('enter_message');
  String get no_messages => get('no_messages');
  String get start_conversation => get('start_conversation');
  String get thinking => get('thinking');
  String get clear_chat => get('clear_chat');

  // ========== Общие ==========

  String get error => get('error');
  String get unknown_error => get('unknown_error');
  String get loading => get('loading');
  String get cancel => get('cancel');
  String get confirm => get('confirm');
  String get delete => get('delete');
  String get retry => get('retry');

  // ========== Тема и язык ==========

  String get theme => get('theme');
  String get theme_system => get('theme_system');
  String get theme_light => get('theme_light');
  String get theme_dark => get('theme_dark');
  String get language => get('language');
  String get english => get('english');
  String get russian => get('russian');

  // ========== Провайдеры ==========

  String get provider => get('provider');
  String get provider_gigachat => get('provider_gigachat');
  String get provider_openai => get('provider_openai');
  String get provider_grok => get('provider_grok');
  String get provider_openrouter => get('provider_openrouter');
  String get provider_custom => get('provider_custom');
  String get base_url => get('base_url');
  String get base_url_hint => get('base_url_hint');
}
