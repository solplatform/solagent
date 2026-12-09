import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/settings/settings_provider.dart';

/// Ключи для сохранения выбранного языка (два для синхронизации с SettingsNotifier)
const _localeKey = 'app_locale';
const _legacyLocaleKey = 'locale';

/// Провайдер для управления языком.
///
/// Null — язык не выбран, MaterialApp подхватит системный через
/// localeResolutionCallback.
/// Locale — пользователь явно выбрал язык в настройках.
final localeProvider = StateNotifierProvider<LocaleNotifier, Locale?>(
  (ref) => LocaleNotifier(),
);

class LocaleNotifier extends StateNotifier<Locale?> {
  LocaleNotifier() : super(null) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    // Читаем из основного ключа, fallback на legacy (SettingsNotifier)
    final saved = prefs.getString(_localeKey) ?? prefs.getString(_legacyLocaleKey);
    state = _parse(saved);
  }

  Future<void> setLocale(Locale locale) async {
    state = locale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_localeKey, locale.languageCode);
    // Синхронизация с SettingsNotifier
    await prefs.setString(_legacyLocaleKey, locale.languageCode);
  }

  Future<void> resetToSystem() async {
    state = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_localeKey);
    await prefs.remove(_legacyLocaleKey);
  }

  Locale? _parse(String? value) {
    switch (value) {
      case 'ru':
        return const Locale('ru');
      case 'en':
        return const Locale('en');
      default:
        return null;
    }
  }
}
