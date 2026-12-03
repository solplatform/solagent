import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../ssh/ssh_errors.dart';
import '../../models/server_profile.dart';

/// Ключ для хранения профилей в SharedPreferences
const _profilesKey = 'server_profiles';

/// Сервис хранения профилей серверов.
///
/// Хранит список профилей как JSON-массив в SharedPreferences.
/// Приватные ключи НЕ хранятся здесь — только keyId.
class ServerProfileStore {
  /// Загрузить все профили
  Future<List<ServerProfile>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_profilesKey);
      if (raw == null || raw.isEmpty) return [];

      final List<dynamic> jsonList = jsonDecode(raw) as List<dynamic>;
      return jsonList
          .map((e) => ServerProfile.fromJson(e as Map<String, dynamic>))
          .toList();
    } on Exception catch (e) {
      throw ServerProfileStoreException(
        code: SshErrorCode.external,
        rawMessage: 'Failed to load server profiles: $e',
      );
    }
  }

  /// Сохранить профиль (добавляет или обновляет по id)
  Future<void> save(ServerProfile profile) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final profiles = await loadAll();

      // Удаляем старый с таким же id если есть
      profiles.removeWhere((p) => p.id == profile.id);

      // Добавляем новый
      profiles.add(profile);

      // Сохраняем
      await prefs.setString(
        _profilesKey,
        jsonEncode(profiles.map((p) => p.toJson()).toList()),
      );
    } on Exception catch (e) {
      throw ServerProfileStoreException(
        code: SshErrorCode.external,
        rawMessage: 'Failed to save server profile: $e',
      );
    }
  }

  /// Удалить профиль по id
  Future<void> delete(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final profiles = await loadAll();

      profiles.removeWhere((p) => p.id == id);

      await prefs.setString(
        _profilesKey,
        jsonEncode(profiles.map((p) => p.toJson()).toList()),
      );
    } on Exception catch (e) {
      throw ServerProfileStoreException(
        code: SshErrorCode.external,
        rawMessage: 'Failed to delete server profile: $e',
      );
    }
  }

  /// Очистить все профили
  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_profilesKey);
    } on Exception catch (e) {
      throw ServerProfileStoreException(
        code: SshErrorCode.external,
        rawMessage: 'Failed to clear server profiles: $e',
      );
    }
  }
}

/// Исключение хранилища профилей серверов.
class ServerProfileStoreException implements Exception {
  final SshErrorCode code;
  final String? rawMessage;

  const ServerProfileStoreException({
    required this.code,
    this.rawMessage,
  });

  @override
  String toString() {
    if (rawMessage != null) {
      return 'ServerProfileStoreException($code): $rawMessage';
    }
    return 'ServerProfileStoreException($code)';
  }
}
