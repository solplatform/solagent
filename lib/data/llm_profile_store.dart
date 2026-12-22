import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/secure_storage_provider.dart';
import '../models/llm_profile.dart';

/// Ключ для хранения профилей LLM в SharedPreferences
const _llmProfilesKey = 'llm_profiles';

/// Заменить устаревший ID модели на актуальный.
///
/// Провайдеры выводят старые модели из эксплуатации: например, у xAI/Grok
/// `grok-3`/`grok-2`/`grok-beta` уже не доступны, актуальная — `grok-4.7`
/// (см. docs.x.ai). Без миграции старый сохранённый профиль падает с 400/404.
@visibleForTesting
String migrateLegacyModelId(String providerId, String model) {
  if (providerId == 'grok') {
    final m = model.trim().toLowerCase();
    if (m == 'grok-beta' ||
        m.startsWith('grok-1') ||
        m.startsWith('grok-2') ||
        m.startsWith('grok-3')) {
      return 'grok-4.7';
    }
  }
  return model;
}

/// Префикс ключей API-ключей в secure storage
const _apiKeySecurePrefix = 'api_key_';

/// Префикс ключей API-ключей в SharedPreferences (fallback)
const _apiKeyPrefsPrefix = 'api_key_prefs_';

/// Сервис хранения LLM-профилей и их API-ключей.
///
/// Хранит список профилей как JSON-массив в SharedPreferences.
/// API-ключи хранятся отдельно в secure storage по ключу `api_key_<profileId>`.
class LlmProfileStore {
  final Ref? _ref;

  LlmProfileStore([this._ref]);

  /// Получить secure storage из провайдера (или использовать напрямую)
  ISecureStorage _storage() {
    if (_ref != null) {
      return _ref.read(secureStorageProvider);
    }
    return SecureStorage();
  }

  /// Получить SharedPreferences
  Future<SharedPreferences> _prefs() async {
    return SharedPreferences.getInstance();
  }

  /// Загрузить все LLM-профили
  Future<List<LlmProfile>> loadAll() async {
    try {
      final prefs = await _prefs();
      final raw = prefs.getString(_llmProfilesKey);
      if (raw == null || raw.isEmpty) return [];

      final List<dynamic> jsonList = jsonDecode(raw) as List<dynamic>;
      return jsonList
          .map((e) => LlmProfile.fromJson(e as Map<String, dynamic>))
          .map((p) {
            final migrated = migrateLegacyModelId(p.providerId, p.model);
            return migrated == p.model ? p : p.copyWith(model: migrated);
          })
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// Сохранить профиль (добавляет или обновляет по id)
  Future<void> save(LlmProfile profile) async {
    try {
      final prefs = await _prefs();
      final profiles = await loadAll();

      // Удаляем старый с таким же id если есть
      profiles.removeWhere((p) => p.id == profile.id);

      // Добавляем новый
      profiles.add(profile);

      // Сохраняем
      await prefs.setString(
        _llmProfilesKey,
        jsonEncode(profiles.map((p) => p.toJson()).toList()),
      );
    } catch (e) {
      // ignore — в будущем можно добавить логирование
    }
  }

  /// Удалить профиль по id (также удаляет apiKey из secure storage)
  Future<void> delete(String id) async {
    try {
      final prefs = await _prefs();
      final profiles = await loadAll();
      profiles.removeWhere((p) => p.id == id);

      await prefs.setString(
        _llmProfilesKey,
        jsonEncode(profiles.map((p) => p.toJson()).toList()),
      );

      // Удаляем apiKey из secure storage
      final storage = _storage();
      await storage.delete(key: '$_apiKeySecurePrefix$id');
    } catch (e) {
      // ignore
    }
  }

  /// Найти профиль по id
  Future<LlmProfile?> getById(String id) async {
    final profiles = await loadAll();
    return profiles.firstWhere(
      (p) => p.id == id,
      orElse: () => throw StateError('Profile not found: $id'),
    );
  }

  /// Очистить все профили
  Future<void> clear() async {
    try {
      final prefs = await _prefs();
      await prefs.remove(_llmProfilesKey);
    } catch (e) {
      // ignore
    }
  }

  // === Методы для работы с API-ключами в secure storage ===

  /// Сохранить API-ключ для профиля в secure storage (fallback — SharedPreferences)
  Future<void> saveApiKey(String profileId, String apiKey) async {
    try {
      final storage = _storage();
      await storage.write(key: '$_apiKeySecurePrefix$profileId', value: apiKey);
    } catch (e) {
      debugPrint('[LlmProfileStore] Secure storage unavailable, fallback to SharedPreferences: $e');
      // Fallback: сохранить в SharedPreferences
      try {
        final prefs = await _prefs();
        await prefs.setString('$_apiKeyPrefsPrefix$profileId', apiKey);
      } catch (e2) {
        debugPrint('[LlmProfileStore] SharedPreferences fallback also failed: $e2');
      }
    }
  }

  /// Получить API-ключ для профиля из secure storage (fallback — SharedPreferences)
  Future<String?> getApiKey(String profileId) async {
    try {
      final storage = _storage();
      final value = await storage.read(key: '$_apiKeySecurePrefix$profileId');
      if (value != null && value.isNotEmpty) return value;
    } catch (e) {
      debugPrint('[LlmProfileStore] Secure storage unavailable, fallback to SharedPreferences: $e');
    }
    // Fallback: прочитать из SharedPreferences
    try {
      final prefs = await _prefs();
      return prefs.getString('$_apiKeyPrefsPrefix$profileId');
    } catch (e) {
      debugPrint('[LlmProfileStore] SharedPreferences fallback also failed: $e');
      return null;
    }
  }

  /// Удалить API-ключ для профиля из secure storage (fallback — SharedPreferences)
  Future<void> deleteApiKey(String profileId) async {
    try {
      final storage = _storage();
      await storage.delete(key: '$_apiKeySecurePrefix$profileId');
    } catch (e) {
      debugPrint('[LlmProfileStore] Secure storage delete failed: $e');
    }
    // Также удалить из SharedPreferences
    try {
      final prefs = await _prefs();
      await prefs.remove('$_apiKeyPrefsPrefix$profileId');
    } catch (e) {
      debugPrint('[LlmProfileStore] SharedPreferences delete also failed: $e');
    }
  }
}

/// Провайдер для LlmProfileStore
final llmProfileStoreProvider = Provider<LlmProfileStore>((ref) {
  return LlmProfileStore(ref);
});
