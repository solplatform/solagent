import 'dart:convert';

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
    debugPrint('SSH KEY SAVE: pem length=${pem.length}, raw(base64) length=${raw.length}');
    // Проверяем roundtrip
    try {
      final roundtrip = base64Encode(base64Decode(raw));
      debugPrint('SSH KEY SAVE: base64 roundtrip OK, roundtrip length=${roundtrip.length}');
      if (roundtrip.length != raw.length) {
        debugPrint('SSH KEY SAVE: WARNING! roundtrip length mismatch: ${raw.length} -> $roundtrip');
      }
    } on Exception catch (e) {
      debugPrint('SSH KEY SAVE: base64 roundtrip ERROR: $e');
    }
    try {
      await _storage.write(key: '$_privateKeyPrefix$id', value: raw);
      debugPrint('SSH KEY SAVE: stored OK');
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
      debugPrint('SSH KEY: raw length=${raw.length} chars');
      // Проверяем что raw — это валидный base64
      try {
        final decoded = base64Decode(raw);
        debugPrint('SSH KEY: base64 decode OK, decoded=${decoded.length} bytes');
      } on Exception catch (e) {
        debugPrint('SSH KEY: base64 DECODE ERROR: $e');
        debugPrint('SSH KEY: raw first 80 chars: ${raw.substring(0, raw.length > 80 ? 80 : raw.length)}');
      }
      final pem = _wrapPem(raw);
      debugPrint('SSH KEY: PEM header=${pem.substring(0, pem.indexOf('\n'))}');
      debugPrint('SSH KEY: PEM footer=${pem.substring(pem.lastIndexOf('\n') + 1)}');
      debugPrint('SSH KEY: PEM total length=${pem.length} chars');
      return pem;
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

  /// Импортировать приватный ключ из PEM-строки
  ///
  /// [id] — уникальный идентификатор ключа (например, UUID)
  /// [pem] — PEM-формат приватного ключа
  Future<void> importPrivateKey(String id, String pem) async {
    // Обрезаем PEM-заголовки — храним как чистый base64
    final raw = _stripPemHeaders(pem);
    try {
      await _storage.write(key: '$_privateKeyPrefix$id', value: raw);
    } on Exception catch (e) {
      throw SshKeyStorageException(
        code: SshErrorCode.external,
        rawMessage: 'Failed to import private key to secure storage: $e',
      );
    }

    // Добавляем id в список
    await _addKeyId(id);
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
