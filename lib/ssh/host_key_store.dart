import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'ssh_errors.dart';

/// Префикс ключей для хостовых ключей в secure storage
const _hostKeyPrefix = 'hostkey:';

/// Хранилище SSH-ключей хоста (host key store).
///
/// Сохраняет fingerprint SHA256 хостового ключа для каждого host:port.
/// Используется для верификации при повторных подключениях.
///
/// На Linux требует libsecret (GNOME Keyring / KWallet).
class HostKeyStore {
  final FlutterSecureStorage _storage;

  HostKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  /// Сформировать ключ secure storage для host:port
  static String _key(String host, int port) => '$_hostKeyPrefix$host:$port';

  /// Сохранить fingerprint SHA256 хостового ключа
  ///
  /// [host] — hostname или IP
  /// [port] — порт SSH
  /// [fingerprintSha256] — SHA256 fingerprint (base64)
  Future<void> saveHostKey(String host, int port, String fingerprintSha256) async {
    try {
      await _storage.write(key: _key(host, port), value: fingerprintSha256);
    } on Exception catch (e) {
      // На Linux flutter_secure_storage может не работать (нет libsecret)
      // Игнорируем — хост-ключ не сохранится, но подключение не сломается
      debugPrint('Warning: failed to save host key for $host:$port: $e');
    }
  }

  /// Прочитать сохранённый fingerprint SHA256
  ///
  /// Возвращает String? — null если ключ не сохранён.
  Future<String?> readHostKey(String host, int port) async {
    try {
      return await _storage.read(key: _key(host, port));
    } on Exception catch (e) {
      // На Linux flutter_secure_storage может не работать
      debugPrint('Warning: failed to read host key for $host:$port: $e');
      return null;
    }
  }

  /// Удалить сохранённый ключ хоста
  Future<void> deleteHostKey(String host, int port) async {
    try {
      await _storage.delete(key: _key(host, port));
    } on Exception catch (e) {
      debugPrint('Warning: failed to delete host key: $e');
    }
  }
}
