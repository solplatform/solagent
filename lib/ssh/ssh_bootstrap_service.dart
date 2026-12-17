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
/// 1. `sshpass -e ssh ...` — идемпотентно добавляет публичный ключ
///    в `~/.ssh/authorized_keys`. Пароль передаётся через env `SSHPASS`
///    (не попадает в argv/ps и не читается из stdin).
/// 2. Подключается по установленному ключу (dartssh2) для проверки.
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
    try {
      // Шаг 1: sshpass + ssh — идемпотентно пишем ключ в authorized_keys
      debugPrint('[Bootstrap] Step 1: install public key via sshpass+ssh...');
      final installResult = await _installKeyViaSshpass(
        profile: profile,
        password: password,
        publicKey: publicKeyAuthorizedKeys,
        deviceId: deviceId,
      );

      if (!installResult.success) {
        debugPrint(
          '[Bootstrap] Step 1 FAILED: code=${installResult.errorCode} '
          'message=${installResult.errorMessage}',
        );
        return installResult;
      }

      // Шаг 2: проверяем подключение по ключу
      debugPrint('[Bootstrap] Step 2: verify key auth...');
      await Future.delayed(const Duration(milliseconds: 500));
      final keyPem = await keyStorage.readPrivateKey(newKeyId);
      if (keyPem == null || keyPem.isEmpty) {
        return SshBootstrapResult.failure(
          code: SshErrorCode.keyNotFound,
          message: 'Private key not found in secure storage',
        );
      }

      List<SSHKeyPair> keyPairs;
      try {
        keyPairs = SSHKeyPair.fromPem(keyPem);
      } catch (e) {
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message: 'Не удалось распознать SSH-ключ: $e',
        );
      }
      if (keyPairs.isEmpty) {
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message: 'Не удалось распознать SSH-ключ',
        );
      }

      return await _connectWithKey(profile, keyPairs);
    } on SshException catch (e) {
      return SshBootstrapResult.failure(
        code: e.code,
        message: e.rawMessage ?? e.toString(),
      );
    } catch (e) {
      // dartssh2 бросает объекты, реализующие SSHError, но не Exception,
      // поэтому ловим всё, а не только Exception.
      return SshBootstrapResult.failure(
        code: SshErrorCode.bootstrapFailed,
        message: e.toString(),
      );
    }
  }

  /// Установить публичный ключ через `sshpass -e ssh` (без ssh-copy-id).
  ///
  /// `ssh-copy-id` не читает stdin и всегда берёт локальный `~/.ssh/id*.pub`,
  /// поэтому ключ пишется удалённой командой напрямую.
  Future<SshBootstrapResult> _installKeyViaSshpass({
    required ServerProfile profile,
    required String password,
    required String publicKey,
    required String deviceId,
  }) async {
    debugPrint(
      '[Bootstrap] _installKeyViaSshpass START user=${profile.username} '
      'host=${profile.host} port=${profile.port}',
    );

    final trimmedKey = publicKey.trim();
    if (!_isValidPublicKey(trimmedKey)) {
      debugPrint('[Bootstrap] Invalid public key format');
      return SshBootstrapResult.failure(
        code: SshErrorCode.bootstrapFailed,
        message: 'Некорректный формат публичного ключа',
      );
    }

    // Проверяем что sshpass установлен
    try {
      final which = await Process.run('which', ['sshpass']);
      debugPrint('[Bootstrap] sshpass found: ${(which.stdout as String).trim()}');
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

    final comment = _extractComment(trimmedKey, deviceId);
    final remoteCommand = buildAuthorizedKeysCommand(
      publicKey: trimmedKey,
      comment: comment,
    );

    final target = '${profile.username}@${resolved.address.address}';
    debugPrint(
      '[Bootstrap] Running: sshpass -e ssh -p ${profile.port} $target <install key>',
    );

    final result = await Process.run(
      'sshpass',
      [
        '-e', // пароль из SSHPASS (не в argv, stdin не читается)
        'ssh',
        '-T',
        '-p',
        '${profile.port}',
        '-o',
        'StrictHostKeyChecking=no',
        '-o',
        'UserKnownHostsFile=/dev/null',
        '-o',
        'LogLevel=ERROR',
        '-o',
        'ConnectTimeout=15',
        '-o',
        'PubkeyAuthentication=no',
        '-o',
        'PreferredAuthentications=password,keyboard-interactive',
        '-o',
        'NumberOfPasswordPrompts=1',
        target,
        remoteCommand,
      ],
      environment: {'SSHPASS': password},
    );

    final stdout = (result.stdout as String).trim();
    final stderr = (result.stderr as String).trim();
    debugPrint(
      '[Bootstrap] exitCode=${result.exitCode} stdout=$stdout stderr=$stderr',
    );

    if (result.exitCode == 0) {
      debugPrint('[Bootstrap] key install SUCCESS');
      return SshBootstrapResult.success();
    }

    final failure = classifySshpassFailure(
      exitCode: result.exitCode,
      stdout: stdout,
      stderr: stderr,
    );
    debugPrint(
      '[Bootstrap] key install FAILED: code=${failure.errorCode} '
      'message=${failure.errorMessage}',
    );
    return failure;
  }

  /// Подключиться по ключу и проверить, что вход по ключу работает.
  ///
  /// Важно: dartssh2 бросает `SSHError`-объекты (например `SSHAuthFailError`),
  /// которые НЕ являются `Exception`, поэтому ловим их явно.
  Future<SshBootstrapResult> _connectWithKey(
    ServerProfile profile,
    List<SSHKeyPair> keyPairs,
  ) async {
    SSHClient? keyClient;
    try {
      final resolved = await resolveHost(profile.host);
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
          final fp = base64Encode(fingerprint);
          if (savedFingerprint != null && savedFingerprint != fp) {
            debugPrint(
              'Host key changed for ${profile.host}:${profile.port}: '
              '$savedFingerprint -> $fp',
            );
          }
          await hostKeyStore.saveHostKey(profile.host, profile.port, fp);
          return true;
        },
      );
      await keyClient.authenticated;
      return SshBootstrapResult.success();
    } on SSHAuthFailError catch (e) {
      debugPrint('[Bootstrap] Step 2 auth failed: $e');
      return SshBootstrapResult.failure(
        code: SshErrorCode.bootstrapVerifyFailed,
        message: e.toString(),
      );
    } on SSHError catch (e) {
      debugPrint('[Bootstrap] Step 2 ssh error: $e');
      return SshBootstrapResult.failure(
        code: SshErrorCode.bootstrapVerifyFailed,
        message: e.toString(),
      );
    } on SshException catch (e) {
      return SshBootstrapResult.failure(
        code: e.code,
        message: e.rawMessage ?? e.toString(),
      );
    } catch (e) {
      debugPrint('[Bootstrap] Step 2 error: $e');
      final es = e.toString().toLowerCase();
      if (es.contains('no address associated') ||
          es.contains('host lookup') ||
          es.contains('name or service not known')) {
        return SshBootstrapResult.failure(
          code: SshErrorCode.bootstrapFailed,
          message:
              'Не удалось разрешить hostname: ${profile.host}. Проверьте подключение к интернету.',
        );
      }
      return SshBootstrapResult.failure(
        code: SshErrorCode.bootstrapVerifyFailed,
        message: e.toString(),
      );
    } finally {
      try {
        keyClient?.close();
      } catch (_) {}
    }
  }
}

/// Проверить, что публичный ключ — одна строка в формате OpenSSH.
bool _isValidPublicKey(String key) {
  if (key.isEmpty) return false;
  if (key.contains('\n') || key.contains('\r')) return false;
  const prefixes = ['ssh-', 'ecdsa-', 'sk-'];
  return prefixes.any(key.startsWith);
}

/// Извлечь comment из строки публичного ключа (третий и далее токены).
/// Если comment отсутствует — fallback `solagent@<deviceId>`.
String _extractComment(String publicKey, String deviceId) {
  final parts = publicKey.split(' ');
  if (parts.length >= 3) {
    final comment = parts.sublist(2).join(' ').trim();
    if (comment.isNotEmpty) return comment;
  }
  return 'solagent@$deviceId';
}

/// Экранировать строку как один аргумент POSIX-shell: `'` -> `'\''`.
@visibleForTesting
String quoteShellArg(String value) {
  return "'${value.replaceAll("'", r"'\''")}'";
}

/// Собрать POSIX sh-команду для идемпотентной установки ключа в authorized_keys.
///
/// - создаёт `~/.ssh` (700) и `~/.ssh/authorized_keys` (600);
/// - удаляет старые ключи с тем же comment (например, `solagent@<deviceId>`);
/// - не дублирует ключ (`grep -qxF`);
/// - не ломает остальные ключи и корректно добавляет перевод строки;
/// - атомарно заменяет authorized_keys через temp-файл.
@visibleForTesting
String buildAuthorizedKeysCommand({
  required String publicKey,
  required String comment,
}) {
  final qKey = quoteShellArg(publicKey);
  final qComment = quoteShellArg(comment);

  final script = '''
(
  if [ -n $qComment ]; then
    grep -vF -- $qComment "\$HOME/.ssh/authorized_keys" > "\$HOME/.ssh/authorized_keys.tmp"
    rc=\$?
    [ "\$rc" -le 1 ] || exit 1
  else
    cp "\$HOME/.ssh/authorized_keys" "\$HOME/.ssh/authorized_keys.tmp"
  fi
  if ! grep -qxF -- $qKey "\$HOME/.ssh/authorized_keys.tmp"; then
    if [ -s "\$HOME/.ssh/authorized_keys.tmp" ] && [ -n "\$(tail -c 1 "\$HOME/.ssh/authorized_keys.tmp")" ]; then
      printf '\\n' >> "\$HOME/.ssh/authorized_keys.tmp"
    fi
    printf '%s\\n' $qKey >> "\$HOME/.ssh/authorized_keys.tmp"
  fi
  mv "\$HOME/.ssh/authorized_keys.tmp" "\$HOME/.ssh/authorized_keys"
)
''';

  return [
    'umask 077',
    r'mkdir -p "$HOME/.ssh"',
    r'chmod 700 "$HOME/.ssh"',
    r'touch "$HOME/.ssh/authorized_keys"',
    r'chmod 600 "$HOME/.ssh/authorized_keys"',
    script.trim(),
    r'chmod 600 "$HOME/.ssh/authorized_keys"',
  ].join(' && ');
}

/// Классифицировать ошибку `sshpass + ssh` по коду возврата и выводу.
///
/// Коды sshpass: 1 — неверный аргумент, 2 — конфликт аргументов,
/// 3 — runtime error, 4 — parse error, 5 — неверный пароль,
/// 6 — неизвестный host key, 7 — изменённый host key.
/// Ошибки самого ssh (в т.ч. auth) возвращаются как 255.
@visibleForTesting
SshBootstrapResult classifySshpassFailure({
  required int exitCode,
  required String stdout,
  required String stderr,
}) {
  final combined = '$stdout\n$stderr'.toLowerCase();
  final raw = _truncate(stderr.isNotEmpty ? stderr : stdout);

  // sshpass: 5 = invalid/incorrect password
  if (exitCode == 5) {
    return SshBootstrapResult.failure(
      code: SshErrorCode.bootstrapAuthFailed,
      message: 'Неверный пароль или запрещена аутентификация по паролю',
    );
  }

  // Сервер не принимает парольную аутентификацию
  if (combined.contains('permission denied (publickey).') ||
      combined.contains('passwordauthentication no') ||
      combined.contains('no supported authentication methods')) {
    return SshBootstrapResult.failure(
      code: SshErrorCode.bootstrapServerNoPasswordAuth,
      message: raw,
    );
  }

  // Неверный пароль / ssh-аутентификация не прошла
  if (combined.contains('permission denied') ||
      combined.contains('authentication failed') ||
      combined.contains('too many authentication failures')) {
    return SshBootstrapResult.failure(
      code: SshErrorCode.bootstrapAuthFailed,
      message: raw,
    );
  }

  // Сетевые ошибки
  if (combined.contains('connection refused') ||
      combined.contains('timed out') ||
      combined.contains('could not resolve hostname') ||
      combined.contains('name or service not known') ||
      combined.contains('no route to host') ||
      combined.contains('network is unreachable')) {
    return SshBootstrapResult.failure(
      code: SshErrorCode.bootstrapFailed,
      message: 'Не удалось подключиться: $raw',
    );
  }

  // sshpass: 6/7 — проблемы с host key
  if (exitCode == 6 || exitCode == 7) {
    return SshBootstrapResult.failure(
      code: SshErrorCode.bootstrapFailed,
      message: 'Ошибка проверки ключа хоста: $raw',
    );
  }

  return SshBootstrapResult.failure(
    code: SshErrorCode.bootstrapFailed,
    message: 'Установка ключа не удалась (exitCode=$exitCode): $raw',
  );
}

/// Обрезать длинный вывод для показа в UI.
String _truncate(String value, {int maxLength = 500}) {
  final trimmed = value.trim();
  if (trimmed.length <= maxLength) return trimmed;
  return '${trimmed.substring(0, maxLength)}…';
}