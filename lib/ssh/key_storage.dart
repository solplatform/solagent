import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'ssh_errors.dart';

/// Префикс ключей в secure storage
const _privateKeyPrefix = 'ssh_private_key_';
const _keyIdsListKey = 'ssh_key_ids';

/// Результат чтения приватного ключа
class PrivateKeyReadResult {
  final String id;
  final String pem;

  const PrivateKeyReadResult({required this.id, required this.pem});
}

/// Хранилище SSH-ключей поверх flutter_secure_storage.
///
/// Приватные ключи хранятся как base64-строка без PEM-заголовков.
/// При чтении заголовок добавляется автоматически — вызывающий код
/// всегда получает валидный PEM.
///
/// На Linux libsecret/keyring не принимает PEM-строки с заголовком
/// "PRIVATE KEY", поэтому ключ хранится как чистый base64.
class SshKeyStorage {
  final FlutterSecureStorage _storage;

  SshKeyStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  /// Сохранить приватный ключ
  ///
  /// [id] — уникальный идентификатор ключа (например, UUID)
  /// [pem] — PEM-формат приватного ключа (заголовки будут обрезаны при сохранении)
  Future<void> savePrivateKey(String id, String pem) async {
    // Обрезаем PEM-заголовки — храним как чистый base64
    final raw = _stripPemHeaders(pem);
    try {
      await _storage.write(key: '$_privateKeyPrefix$id', value: raw);
    } on Exception catch (e) {
      throw SshKeyStorageException(
        code: SshErrorCode.external,
        rawMessage: 'Failed to save private key to secure storage: $e',
      );
    }

    // Добавляем id в список
    await _addKeyId(id);
  }

  /// Прочитать приватный ключ по id
  ///
  /// Возвращает валидный PEM с заголовками.
  Future<String?> readPrivateKey(String id) async {
    try {
      final raw = await _storage.read(key: '$_privateKeyPrefix$id');
      if (raw == null || raw.isEmpty) return null;
      // Добавляем PEM-заголовки
      return _wrapPem(raw);
    } on Exception catch (e) {
      throw SshKeyStorageException(
        code: SshErrorCode.external,
        rawMessage: 'Failed to read private key from secure storage: $e',
      );
    }
  }

  /// Удалить приватный ключ по id
  Future<void> deletePrivateKey(String id) async {
    try {
      await _storage.delete(key: '$_privateKeyPrefix$id');
    } on Exception catch (e) {
      throw SshKeyStorageException(
        code: SshErrorCode.external,
        rawMessage: 'Failed to delete private key from secure storage: $e',
      );
    }

    // Удаляем id из списка
    await _removeKeyId(id);
  }

  /// Получить список id сохранённых ключей
  Future<List<String>> listKeyIds() async {
    try {
      final raw = await _storage.read(key: _keyIdsListKey);
      if (raw == null || raw.isEmpty) return [];

      return raw.split(',').where((id) => id.isNotEmpty).toList();
    } on Exception catch (e) {
      throw SshKeyStorageException(
        code: SshErrorCode.external,
        rawMessage: 'Failed to list SSH key IDs: $e',
      );
    }
  }

  /// Добавить id в список
  Future<void> _addKeyId(String id) async {
    try {
      final raw = await _storage.read(key: _keyIdsListKey) ?? '';
      final ids = raw.split(',').where((s) => s.isNotEmpty && s != id).toList();
      ids.add(id);
      await _storage.write(key: _keyIdsListKey, value: ids.join(','));
    } on Exception catch (e) {
      // Не бросаем — список ключей вторичен, приватный ключ сохранён выше
      debugPrint('Warning: failed to update SSH key IDs list: $e');
    }
  }

  /// Удалить id из списка
  Future<void> _removeKeyId(String id) async {
    try {
      final raw = await _storage.read(key: _keyIdsListKey) ?? '';
      final ids = raw.split(',').where((s) => s.isNotEmpty && s != id).toList();
      await _storage.write(key: _keyIdsListKey, value: ids.join(','));
    } on Exception catch (e) {
      debugPrint('Warning: failed to remove SSH key ID from list: $e');
    }
  }

  /// Обрезать PEM-заголовки, оставить чистый base64
  static String _stripPemHeaders(String pem) {
    final lines = pem
        .split('\n')
        .map((l) => l.trim())
        .where((l) =>
            l.isNotEmpty &&
            !l.startsWith('-----BEGIN') &&
            !l.startsWith('-----END'))
        .join();
    return lines;
  }

  /// Обернуть base64 в PEM-заголовки OpenSSH PRIVATE KEY
  static String _wrapPem(String base64) {
    final chunks = <String>[];
    for (var i = 0; i < base64.length; i += 72) {
      final end = i + 72 < base64.length ? i + 72 : base64.length;
      chunks.add(base64.substring(i, end));
    }
    return '-----BEGIN OPENSSH PRIVATE KEY-----\n'
        '${chunks.join('\n')}\n'
        '-----END OPENSSH PRIVATE KEY-----';
  }
}
