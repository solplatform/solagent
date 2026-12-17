import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';

import 'host_key_store.dart';
import 'key_storage.dart';
import 'ssh_dns_resolver.dart';
import 'ssh_bootstrap_result.dart';
import 'ssh_errors.dart';
import '../../models/server_profile.dart';

/// Сервис bootstrap-установки SSH-ключа по паролю.
///
/// Алгоритм:
/// 1. Удаляет старый known_hosts для хоста.
/// 2. `sshpass -p 'password' ssh-copy-id -o StrictHostKeyChecking=no user@host`
/// 3. Проверяет подключение по ключу.
///
/// **Пароль нигде не сохраняется.** Хранится только в памяти на время метода.
class SshBootstrapService {
  /// Установить публичный ключ на сервер по паролю.
  Future<SshBootstrapResult> installKey({
    required ServerProfile profile,
    required String password,
    required String publicKeyAuthorizedKeys,
    required SshKeyStorage keyStorage,
    required String newKeyId,
    required String deviceId,
  }) async {
    try {
      // Шаг 1: удаляем старый known_hosts для хоста
      await _cleanKnownHosts(profile);

      // Шаг 2: sshpass + ssh-copy-id
      debugPrint('[Bootstrap] Step 2: ssh-copy-id...');
      final copyResult = await _copyKeyViaSshpass(
        profile: profile,
        password: password,
        publicKey: publicKeyAuthorizedKeys,
      );

      if (!copyResult.success) {
        debugPrint('[Bootstrap] Step 2 FAILED: ${copyResult.errorMessage}');
        return copyResult;
      }

      // Шаг 3: проверяем подключение по ключу
      debugPrint('[Bootstrap] Step 3: verify key auth...');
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

      await _connectWithKey(profile, keyPairs);
      return SshBootstrapResult.success();
    } on SshException {
      rethrow;
    } on Exception catch (e) {
      return _classifyException(e);
    }
  }

  /// Удалить старый known_hosts для хоста
  Future<void> _cleanKnownHosts(ServerProfile profile) async {
    try {
      final resolved = await resolveHost(profile.host);
      final cmd = "ssh-keygen -f '\$HOME/.ssh/known_hosts' -R '${resolved.address.address}' 2>/dev/null || true";
      await Process.run('bash', ['-c', cmd]);
    } catch (_) {}
  }

  /// Копируем ключ через sshpass + ssh-copy-id (stdin, без файлов)
  Future<SshBootstrapResult> _copyKeyViaSshpass({
    required ServerProfile profile,
    required String password,
    required String publicKey,
  }) async {
    debugPrint('[Bootstrap] _copyKeyViaSshpass START user=${profile.username} host=${profile.host} port=${profile.port}');

    // Проверяем что sshpass установлен
    try {
      final which = await Process.run('which', ['sshpass']);
      debugPrint('[Bootstrap] sshpass found: ${which.stdout}');
      if ((which.stdout as String).trim().isEmpty) {
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message: 'sshpass не установлен. Установите: sudo apt install sshpass',
        );
      }
    } catch (e) {
      debugPrint('[Bootstrap] sshpass check ERROR: $e');
      return SshBootstrapResult.failure(
        code: SshErrorCode.bootstrapFailed,
        message: 'Ошибка проверки sshpass: $e',
      );
    }

    final resolved = await resolveHost(profile.host);
    debugPrint('[Bootstrap] Resolved to ${resolved.address.address}');

    // Экранируем пароль от $ для bash
    final escapedPassword = password.replaceAll(r'$', r'\$');

    // Передаём ключ через stdin — без файлов, без гонок
    // echo "<pubkey>" | sshpass -p 'password' ssh-copy-id -f user@host
    final cmd = '''
      echo '${publicKey.replaceAll("'", r"'\''")}' | \\
      sshpass -p '$escapedPassword' \\
        ssh-copy-id \\
        -f \\
        -o StrictHostKeyChecking=no \\
        -o UserKnownHostsFile=/dev/null \\
        -p ${profile.port} \\
        '${profile.username}@${resolved.address.address}'
    ''';

    debugPrint('[Bootstrap] Running: echo <pubkey> | sshpass ... ssh-copy-id -f ${profile.username}@${resolved.address.address}');
    final result = await Process.run('bash', ['-c', cmd]);
    final stdout = (result.stdout as String).trim();
    final stderr = (result.stderr as String).trim();
    debugPrint('[Bootstrap] exitCode=${result.exitCode} stdout=$stdout stderr=$stderr');

    if (result.exitCode != 0) {
      final combined = '$stdout\n$stderr'.toLowerCase();
      debugPrint('[Bootstrap] ssh-copy-id failed: $combined');
      if (combined.contains('permission denied') ||
          combined.contains('auth') ||
          combined.contains('password')) {
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapAuthFailed,
          message: 'Неверный пароль или запрещена аутентификация по паролю',
        );
      }
      return SshBootstrapResult.failure(
        code: SshErrorCode.bootstrapFailed,
        message: 'ssh-copy-id failed: $combined',
      );
    }

    debugPrint('[Bootstrap] ssh-copy-id SUCCESS');
    return SshBootstrapResult.success();
  }

  /// Подключиться по ключу
  Future<void> _connectWithKey(ServerProfile profile, List<SSHKeyPair> keyPairs) async {
    final resolved = await resolveHost(profile.host);
    final socket = await SSHSocket.connect(
      resolved.address.address, profile.port,
      timeout: const Duration(seconds: 15),
    );
    final keyClient = SSHClient(
      socket, username: profile.username, identities: [...keyPairs],
      onVerifyHostKey: (type, fingerprint) async {
        final hostKeyStore = HostKeyStore();
        final savedFingerprint = await hostKeyStore.readHostKey(profile.host, profile.port);
        if (savedFingerprint == null) {
          final fp = base64Encode(fingerprint);
          await hostKeyStore.saveHostKey(profile.host, profile.port, fp);
          return true;
        }
        return savedFingerprint == base64Encode(fingerprint);
      },
    );
    await keyClient.authenticated;
    keyClient.close();
  }

  /// Классифицировать ошибку по строке
  SshBootstrapResult _classifyException(Exception e) {
    final es = e.toString().toLowerCase();
    if (es.contains('no address associated') ||
        es.contains('host lookup') ||
        es.contains('name or service not known')) {
      return SshBootstrapResult.failure(
        code: SshErrorCode.bootstrapFailed,
        message: 'Не удалось разрешить hostname: ${e.toString()}',
      );
    }
    if (es.contains('denied') || es.contains('refused')) {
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
}