import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';

import 'host_key_store.dart';
import 'key_storage.dart';
import 'ssh_dns_resolver.dart';
import 'ssh_bootstrap_result.dart';
import 'ssh_errors.dart';
import '../../models/server_profile.dart';

/// Сервис bootstrap-установки SSH-ключа по паролю.
///
/// Алгоритм:
/// 1. Подключается по паролю через `onPasswordRequest`.
/// 2. Идемпотентно добавляет публичный ключ в `~/.ssh/authorized_keys`.
/// 3. Отключается, подключается по ключу для проверки.
/// 4. При успехе — возвращает `SshBootstrapResult.success()`.
/// 5. При ошибке — возвращает результат с кодом ошибки.
///
/// **Пароль нигде не сохраняется.** Хранится только в памяти на время метода.
class SshBootstrapService {
  /// Установить публичный ключ на сервер по паролю.
  ///
  /// [profile] — параметры подключения (host, port, username)
  /// [password] — пароль для аутентификации (не сохраняется!)
  /// [publicKeyAuthorizedKeys] — строка публичного ключа для authorized_keys
  /// [keyStorage] — хранилище приватных ключей
  /// [newKeyId] — id нового ключа, уже сохранённого в keyStorage
  /// [deviceId] — уникальный идентификатор устройства (для идентификации ключей)
  Future<SshBootstrapResult> installKey({
    required ServerProfile profile,
    required String password,
    required String publicKeyAuthorizedKeys,
    required SshKeyStorage keyStorage,
    required String newKeyId,
    required String deviceId,
  }) async {
    var _password = password;

    SSHClient? passwordClient;

    final resolved = await resolveHost(profile.host);

    try {
      // ===== Шаг 1: подключение по паролю =====
      try {
        final socket = await SSHSocket.connect(
          resolved.address.address,
          profile.port,
          timeout: const Duration(seconds: 15),
        );

        passwordClient = SSHClient(
          socket,
          username: profile.username,
          identities: [],
          onPasswordRequest: () => _password,
          onVerifyHostKey: (type, fingerprint) async => true,
        );
      } on SshException {
        rethrow;
      } on Exception catch (e) {
        final errorStr = e.toString().toLowerCase();
        if (errorStr.contains('no address associated') ||
            errorStr.contains('host lookup') ||
            errorStr.contains('name or service not known')) {
          return SshBootstrapResult.failure(
            code: SshErrorCode.bootstrapFailed,
            message: 'Не удалось разрешить hostname: ${profile.host}. Проверьте подключение к интернету.',
          );
        }
        if (errorStr.contains('passwordauthentication') ||
            errorStr.contains('password auth') ||
            errorStr.contains('unsupported auth method') ||
            errorStr.contains('no more auth methods')) {
          return SshBootstrapResult.failure(
            code: SshErrorCode.bootstrapServerNoPasswordAuth,
            message: e.toString(),
          );
        }
        if (errorStr.contains('auth') ||
            errorStr.contains('password') ||
            errorStr.contains('denied') ||
            errorStr.contains('refused')) {
          return SshBootstrapResult.failure(
            code: SshErrorCode.bootstrapAuthFailed,
            message: e.toString(),
          );
        }
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message: e.toString(),
        );
      }

      // ===== Шаг 2: идемпотентная установка ключа =====
      try {
        await _installAuthorizedKey(
          passwordClient,
          publicKeyAuthorizedKeys,
          deviceId,
        );
      } on Exception catch (e) {
        passwordClient?.close();
        passwordClient = null;
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message: e.toString(),
        );
      }

      // ===== Шаг 3: проверка входа по ключу =====
      passwordClient?.close();
      passwordClient = null;

      await Future.delayed(const Duration(milliseconds: 500));

      final keyPem = await keyStorage.readPrivateKey(newKeyId);
      if (keyPem == null || keyPem.isEmpty) {
        return SshBootstrapResult.failure(
          code: SshErrorCode.keyNotFound,
          message: 'Private key not found in secure storage',
        );
      }

      final keyPairs = SSHKeyPair.fromPem(keyPem);

      if (keyPairs.isEmpty) {
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message: 'Не удалось распознать SSH-ключ',
        );
      }

      SSHClient? keyClient;
      try {
        final socket = await SSHSocket.connect(
          resolved.address.address,
          profile.port,
          timeout: const Duration(seconds: 15),
        );

        keyClient = SSHClient(
          socket,
          username: profile.username,
          identities: [...keyPairs],
          onVerifyHostKey: (type, fingerprint) async {
            final hostKeyStore = HostKeyStore();
            final savedFingerprint =
                await hostKeyStore.readHostKey(profile.host, profile.port);

            if (savedFingerprint == null) {
              final fingerprintSha256 = base64Encode(fingerprint);
              await hostKeyStore.saveHostKey(
                profile.host,
                profile.port,
                fingerprintSha256,
              );
              return true;
            }

            final fingerprintSha256 = base64Encode(fingerprint);
            if (savedFingerprint != fingerprintSha256) {
              return false;
            }
            return true;
          },
        );
      } on Exception catch (e) {
        final errorStr = e.toString().toLowerCase();
        if (errorStr.contains('auth') ||
            errorStr.contains('password') ||
            errorStr.contains('publickey')) {
          return SshBootstrapResult.failure(
            code: SshErrorCode.bootstrapVerifyFailed,
            message: e.toString(),
          );
        }
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message: e.toString(),
        );
      }

      keyClient?.close();
      return SshBootstrapResult.success();
    } finally {
      try {
        passwordClient?.close();
      } catch (_) {}
      _password = '';
    }
  }

  /// Добавить публичный ключ в authorized_keys.
  ///
  /// Удаляет только ключи этого устройства (по deviceId),
  /// ключи других устройств остаются.
  Future<void> _installAuthorizedKey(
    SSHClient client,
    String publicKeyAuthorizedKeys,
    String deviceId,
  ) async {
    await client.execute('mkdir -p ~/.ssh && chmod 700 ~/.ssh');

    final checkResult = await client.execute(
      'cat ~/.ssh/authorized_keys 2>/dev/null || echo "__EMPTY__"',
    );

    final stdoutBytes = <int>[];
    await for (final data in checkResult.stdout) {
      stdoutBytes.addAll(data);
    }
    final existingKeys = String.fromCharCodes(stdoutBytes).trim();

    // Извлекаем comment из нового ключа: "ssh-ed25519 <base64> solagent@<deviceId>"
    final parts = publicKeyAuthorizedKeys.split(' ');
    final newKeyComment = parts.length >= 3 ? parts[2] : '';

    // Удаляем только ключи с этим же comment (это же устройство)
    // Ключи других устройств (другие deviceId, serj@, server@) остаются
    final filteredLines = existingKeys
        .split('\n')
        .where((line) {
          if (line.isEmpty) return false;
          final lineParts = line.split(' ');
          if (lineParts.length < 3) return true;
          // Если comment совпадает с новым — удаляем (это это же устройство)
          return lineParts[2] != newKeyComment;
        })
        .where((line) => line.isNotEmpty)
        .toList();

    final content = filteredLines.isEmpty
        ? publicKeyAuthorizedKeys
        : '${filteredLines.join('\n')}\n$publicKeyAuthorizedKeys';
    final keyB64 = base64Encode(utf8.encode(content));
    await client.execute('echo "$keyB64" | base64 -d > ~/.ssh/authorized_keys');

    await client.execute('chmod 600 ~/.ssh/authorized_keys');
  }
}
