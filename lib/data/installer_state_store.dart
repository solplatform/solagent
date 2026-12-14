/// Persistence store для состояния установщика.
///
/// Хранит список шагов установки со статусами в shared_preferences,
/// привязка к серверу через chatId (profile.id).

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/installer_step.dart';

class InstallerStateStore {
  static const _prefix = 'installer_state_';

  /// Ключ для shared_preferences: installer_state_{chatId}.
  static String _key(String chatId) => '${_prefix}$chatId';

  /// Сохранить шаги установки со статусами.
  Future<void> save(String chatId, List<InstallerStep> steps) async {
    final prefs = await SharedPreferences.getInstance();
    final data = steps.map((s) => s.toJson()).toList();
    await prefs.setString(_key(chatId), jsonEncode(data));
  }

  /// Загрузить шаги установки со статусами.
  /// Возвращает пустой список если данные отсутствуют.
  Future<List<InstallerStep>> load(String chatId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(chatId));
    if (raw == null || raw.isEmpty) return [];

    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map((e) => InstallerStep.fromJsonPersisted(e))
          .toList();
    } on Exception catch (e) {
      debugPrint('[InstallerStateStore] Failed to load state for $chatId: $e');
      return [];
    }
  }

  /// Удалить сохранённое состояние установки.
  Future<void> clear(String chatId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(chatId));
  }

  /// Проверить, есть ли сохранённое состояние для chatId.
  Future<bool> hasState(String chatId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_key(chatId));
  }
}
