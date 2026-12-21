import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Абстрактный интерфейс для secure storage
abstract class ISecureStorage {
  Future<String?> read({String? key});
  Future<void> write({String? key, String? value});
  Future<void> delete({String? key});
  Future<Map<String, String>> readAll();
  Future<void> deleteAll();
}

/// Реализация через flutter_secure_storage для продакшена
class SecureStorage implements ISecureStorage {
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read({String? key}) async {
    try {
      if (key == null) return null;
      return await _storage.read(key: key);
    } catch (e) {
      return null;
    }
  }

  @override
  Future<void> write({String? key, String? value}) async {
    try {
      if (key != null) {
        await _storage.write(key: key, value: value);
      }
    } catch (e) {
      // ignore
    }
  }

  @override
  Future<void> delete({String? key}) async {
    try {
      if (key != null) {
        await _storage.delete(key: key);
      }
    } catch (e) {
      // ignore
    }
  }

  @override
  Future<Map<String, String>> readAll() async {
    try {
      return await _storage.readAll();
    } catch (e) {
      return {};
    }
  }

  @override
  Future<void> deleteAll() async {
    try {
      await _storage.deleteAll();
    } catch (e) {
      // ignore
    }
  }
}

/// Тестовая реализация secure storage
class TestSecureStorage implements ISecureStorage {
  final Map<String, String> _data = {};

  @override
  Future<String?> read({String? key}) async => _data[key];

  @override
  Future<void> write({String? key, String? value}) async {
    if (key != null) _data[key] = value ?? '';
  }

  @override
  Future<void> delete({String? key}) async => _data.remove(key);

  @override
  Future<Map<String, String>> readAll() async => Map.from(_data);

  @override
  Future<void> deleteAll() async => _data.clear();
}

/// Провайдер для secure storage.
///
/// В продакшене возвращает реальную реализацию через flutter_secure_storage.
/// В тестах можно переопределить через `overrides: [secureStorageProvider.overrideWith(...)]`.
final secureStorageProvider = Provider<ISecureStorage>((ref) {
  return SecureStorage();
});
