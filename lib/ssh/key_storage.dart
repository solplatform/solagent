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
/// На Linux flutter_secure_storage требует libsecret (GNOME Keyring / KWallet).
/// Если библиотека не установлена, бросается SshKeyStorageException
/// с кодом SshErrorCode.libsecretNotInstalled.
class SshKeyStorage {
  final FlutterSecureStorage _storage;

  SshKeyStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();


  /// Сохранить приватный ключ
  ///
  /// [id] — уникальный идентификатор ключа (например, UUID)
  /// [pem] — PEM-формат приватного ключа (заголовки будут обрезаны при сохранении)
  Future<void> savePrivateKey(String id, String pem) async {
    debugPrint('[KeyStorage] savePrivateKey id=$id pemLength=${pem.length}');
    // Обрезаем PEM-заголовки — храним как чистый base64
    final raw = _stripPemHeaders(pem);
    debugPrint('[KeyStorage] Stripped raw length=${raw.length} first40=${raw.substring(0, raw.length > 40 ? 40 : raw.length)}');
    // Проверяем roundtrip
    try {
      final roundtrip = base64Encode(base64Decode(raw));
      if (roundtrip.length != raw.length) {
        debugPrint('Warning: base64 roundtrip length mismatch: ${raw.length} -> $roundtrip');
      }
    } on Exception catch (e) {
      debugPrint('Warning: base64 roundtrip error: $e');
    }
    try {
      await _storage.write(key: '$_privateKeyPrefix$id', value: raw);
      debugPrint('[KeyStorage] savePrivateKey OK id=$id');
    } on Exception catch (e) {
      debugPrint('[KeyStorage] savePrivateKey ERROR id=$id error=$e');
      throw _wrapStorageError(e, 'Failed to save private key to secure storage');
    }

    // Добавляем id в список
    try {
      await _addKeyId(id);
      debugPrint('[KeyStorage] savePrivateKey keyId added id=$id');
    } catch (e) {
      debugPrint('[KeyStorage] savePrivateKey keyId add ERROR id=$id error=$e');
    }
  }

  /// Прочитать приватный ключ по id
  ///
  /// Возвращает валидный PEM с заголовками.
  Future<String?> readPrivateKey(String id) async {
    debugPrint('[KeyStorage] readPrivateKey id=$id');
    try {
      final raw = await _storage.read(key: '$_privateKeyPrefix$id');
      debugPrint('[KeyStorage] readPrivateKey raw=${raw == null ? 'null' : 'length=${raw.length} first40=${raw.substring(0, raw.length > 40 ? 40 : raw.length)}'}');
      if (raw == null || raw.isEmpty) {
        debugPrint('[KeyStorage] readPrivateKey EMPTY id=$id');
        return null;
      }
      // Проверяем что raw — это валидный base64
      try {
        final decoded = base64Decode(raw);
        debugPrint('base64 decode OK, decoded=${decoded.length} bytes');
      } on Exception catch (e) {
        debugPrint('base64 DECODE ERROR: $e');
        debugPrint('raw first 80 chars: ${raw.substring(0, raw.length > 80 ? 80 : raw.length)}');
      }
      final pem = _wrapPem(raw);
      debugPrint('[KeyStorage] readPrivateKey OK id=$id pemLength=${pem.length}');
      return pem;
    } on Exception catch (e) {
      debugPrint('[KeyStorage] readPrivateKey ERROR id=$id error=$e');
      throw _wrapStorageError(e, 'Failed to read private key from secure storage');
    }
  }

  /// Удалить приватный ключ по id
  Future<void> deletePrivateKey(String id) async {
    debugPrint('[KeyStorage] deletePrivateKey id=$id');
    try {
      await _storage.delete(key: '$_privateKeyPrefix$id');
      debugPrint('[KeyStorage] deletePrivateKey OK id=$id');
    } on Exception catch (e) {
      debugPrint('[KeyStorage] deletePrivateKey ERROR id=$id error=$e');
      throw _wrapStorageError(e, 'Failed to delete private key from secure storage');
    }

    // Удаляем id из списка
    try {
      await _removeKeyId(id);
      debugPrint('[KeyStorage] deletePrivateKey keyId removed id=$id');
    } catch (e) {
      debugPrint('[KeyStorage] deletePrivateKey keyId remove ERROR id=$id error=$e');
    }
  }

  /// Получить список id сохранённых ключей
  Future<List<String>> listKeyIds() async {
    debugPrint('[KeyStorage] listKeyIds');
    try {
      final raw = await _storage.read(key: _keyIdsListKey);
      debugPrint('[KeyStorage] listKeyIds raw=$raw');
      if (raw == null || raw.isEmpty) return [];

      final ids = raw.split(',').where((id) => id.isNotEmpty).toList();
      debugPrint('[KeyStorage] listKeyIds count=${ids.length} ids=$ids');
      return ids;
    } on Exception catch (e) {
      debugPrint('[KeyStorage] listKeyIds ERROR error=$e');
      throw _wrapStorageError(e, 'Failed to list SSH key IDs');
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
    debugPrint('[KeyStorage] importPrivateKey id=$id pemLength=${pem.length}');
    // Обрезаем PEM-заголовки — храним как чистый base64
    final raw = _stripPemHeaders(pem);
    try {
      await _storage.write(key: '$_privateKeyPrefix$id', value: raw);
      debugPrint('[KeyStorage] importPrivateKey OK id=$id');
    } on Exception catch (e) {
      debugPrint('[KeyStorage] importPrivateKey ERROR id=$id error=$e');
      throw _wrapStorageError(e, 'Failed to import private key to secure storage');
    }

    // Добавляем id в список
    try {
      await _addKeyId(id);
      debugPrint('[KeyStorage] importPrivateKey keyId added id=$id');
    } catch (e) {
      debugPrint('[KeyStorage] importPrivateKey keyId add ERROR id=$id error=$e');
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

  /// Обернуть ошибку secure storage в SshKeyStorageException.
  ///
  /// На Linux flutter_secure_storage использует libsecret. Если libsecret
  /// не установлен, ошибка содержит строки "libsecret" / "Keyring" / "KWallet"
  /// — в этом случае бросаем понятное исключение без технического мусора.
  static SshKeyStorageException _wrapStorageError(Exception e, String context) {
    final errorStr = e.toString().toLowerCase();
    if (errorStr.contains('libsecret') ||
        errorStr.contains('keyring') ||
        errorStr.contains('kwallet') ||
        errorStr.contains('all authentication methods failed')) {
      return SshKeyStorageException(
        code: SshErrorCode.libsecretNotInstalled,
        rawMessage: '$context: $e',
      );
    }
    return SshKeyStorageException(
      code: SshErrorCode.external,
      rawMessage: '$context: $e',
    );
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
