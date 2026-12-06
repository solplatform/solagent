import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ключ для сохранения выбранного языка
const _localeKey = 'app_locale';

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
    final saved = prefs.getString(_localeKey);
    state = _parse(saved);
  }

  Future<void> setLocale(Locale locale) async {
    state = locale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_localeKey, locale.languageCode);
  }

  Future<void> resetToSystem() async {
    state = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_localeKey);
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
