import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';

import 'host_key_store.dart';
import 'key_storage.dart';
import 'local_ssh_keys_loader.dart';
import 'ssh_dns_resolver.dart';
import 'ssh_bootstrap_result.dart';
import 'ssh_errors.dart';
import '../../models/server_profile.dart';

/// Сервис bootstrap-установки SSH-ключа по паролю.
///
/// Алгоритм:
/// 1. Подключается по паролю через dartssh2 (`onPasswordRequest`) — pure Dart,
///    без внешних бинарников, работает на Android/iOS/desktop. Выполняет
///    удалённую sh-команду, идемпотентно добавляющую публичный ключ
///    в `~/.ssh/authorized_keys`.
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
  /// [extraIdentityPaths] — дополнительные файлы ключей (из `ssh -i <file>`
  ///   пользовательской SSH-команды); пробуются вместе с `~/.ssh/id_*`.
  Future<SshBootstrapResult> installKey({
    required ServerProfile profile,
    required String password,
    required String publicKeyAuthorizedKeys,
    required SshKeyStorage keyStorage,
    required String newKeyId,
    required String deviceId,
    List<String> extraIdentityPaths = const [],
  }) async {
    try {
      SshBootstrapResult? installResult;

      // Шаг 1a: подключаемся по паролю (dartssh2) и идемпотентно пишем ключ
      if (password.isNotEmpty) {
        debugPrint('[Bootstrap] Step 1a: install public key via password auth...');
        installResult = await _installKeyViaPassword(
          profile: profile,
          password: password,
          publicKey: publicKeyAuthorizedKeys,
          deviceId: deviceId,
        );
        if (installResult.success) {
          debugPrint('[Bootstrap] password install SUCCESS');
        } else {
          debugPrint(
            '[Bootstrap] Step 1a FAILED: code=${installResult.errorCode} '
            'message=${installResult.errorMessage}',
          );
        }
      } else {
        debugPrint('[Bootstrap] Step 1a skipped: password is empty');
      }

      // Шаг 1b: fallback на локальные SSH-ключи пользователя (~/.ssh/id_*),
      // если пароль не задан или сервер его отклонил (вход по ключу без пароля).
      final needLocalKeys = installResult == null ||
          installResult.errorCode == SshErrorCode.bootstrapAuthFailed;
      if (needLocalKeys) {
        final localKeys = await LocalSshKeysLoader.load(
          extraPaths: extraIdentityPaths,
        );
        if (localKeys.isNotEmpty) {
          debugPrint(
            '[Bootstrap] Step 1b: install public key via local SSH keys '
            '(${localKeys.length} pair(s))...',
          );
          final localResult = await _installKeyViaLocalKeys(
            profile: profile,
            keyPairs: localKeys,
            publicKey: publicKeyAuthorizedKeys,
            deviceId: deviceId,
          );
          if (localResult.success) {
            installResult = localResult;
          } else {
            debugPrint(
              '[Bootstrap] Step 1b FAILED: code=${localResult.errorCode} '
              'message=${localResult.errorMessage}',
            );
            installResult ??= localResult;
          }
        } else {
          debugPrint('[Bootstrap] Step 1b skipped: no usable local SSH keys');
        }
      }

      if (installResult == null || !installResult.success) {
        final failure = installResult ??
            SshBootstrapResult.failure(
              code: SshErrorCode.passwordRequired,
              message: passwordRequiredMessage(mobile: _isMobilePlatform),
            );
        debugPrint(
          '[Bootstrap] Step 1 FAILED: code=${failure.errorCode} '
          'message=${failure.errorMessage}',
        );
        return failure;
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

  /// Установить публичный ключ: подключение по паролю через dartssh2
  /// (pure Dart, работает на всех платформах, без `sshpass`) и удалённая
  /// POSIX sh-команда, идемпотентно пишущая ключ в `authorized_keys`.
  Future<SshBootstrapResult> _installKeyViaPassword({
    required ServerProfile profile,
    required String password,
    required String publicKey,
    required String deviceId,
  }) async {
    debugPrint(
      '[Bootstrap] _installKeyViaPassword START user=${profile.username} '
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

    final comment = _extractComment(trimmedKey, deviceId);
    final remoteCommand = buildAuthorizedKeysCommand(
      publicKey: trimmedKey,
      comment: comment,
    );

    SSHClient? client;
    try {
      client = await _connectWithPassword(profile, password);
      debugPrint('[Bootstrap] password auth OK, installing key...');

      final install = await _runRemoteInstall(client, remoteCommand);
      if (install.success) debugPrint('[Bootstrap] key install SUCCESS');
      return install;
    } catch (e) {
      final failure = classifyBootstrapError(
        e,
        host: profile.host,
        port: profile.port,
        username: profile.username,
      );
      debugPrint(
        '[Bootstrap] key install FAILED: code=${failure.errorCode} '
        'message=${failure.errorMessage}',
      );
      return failure;
    } finally {
      try {
        client?.close();
      } catch (_) {}
    }
  }

  /// Выполнить удалённую команду установки ключа и вернуть результат.
  Future<SshBootstrapResult> _runRemoteInstall(
    SSHClient client,
    String remoteCommand,
  ) async {
    final result = await _execCommand(client, remoteCommand);
    final stdout = result.stdout.trim();
    final stderr = result.stderr.trim();
    final exitCode = result.exitCode ?? 0;
    debugPrint(
      '[Bootstrap] remote install exitCode=$exitCode '
      'stdout=$stdout stderr=$stderr',
    );

    if (exitCode != 0) {
      return SshBootstrapResult.failure(
        code: SshErrorCode.bootstrapFailed,
        message: 'Не удалось записать authorized_keys (exitCode=$exitCode): '
            '${_truncate(stderr.isNotEmpty ? stderr : stdout)}',
      );
    }
    return SshBootstrapResult.success();
  }

  /// Установить публичный ключ, подключившись локальным SSH-ключом
  /// пользователя (`~/.ssh/id_*`) — когда пароля на сервере нет.
  Future<SshBootstrapResult> _installKeyViaLocalKeys({
    required ServerProfile profile,
    required List<SSHKeyPair> keyPairs,
    required String publicKey,
    required String deviceId,
  }) async {
    debugPrint(
      '[Bootstrap] _installKeyViaLocalKeys START user=${profile.username} '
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

    final comment = _extractComment(trimmedKey, deviceId);
    final remoteCommand = buildAuthorizedKeysCommand(
      publicKey: trimmedKey,
      comment: comment,
    );

    SSHClient? client;
    try {
      final resolved = await resolveHost(profile.host);
      debugPrint('[Bootstrap] Resolved to ${resolved.address.address}');
      final socket = await SSHSocket.connect(
        resolved.address.address,
        profile.port,
        timeout: const Duration(seconds: 15),
      );
      client = SSHClient(
        socket,
        username: profile.username,
        identities: [...keyPairs],
        printDebug: (msg) => debugPrint('[Bootstrap-SSH-local] $msg'),
        onVerifyHostKey: (type, fingerprint) =>
            _onVerifyHostKey(profile, type, fingerprint),
      );
      await client.authenticated;
      debugPrint('[Bootstrap] local key auth OK, installing key...');

      final install = await _runRemoteInstall(client, remoteCommand);
      if (install.success) {
        debugPrint('[Bootstrap] key install (local key) SUCCESS');
      }
      return install;
    } catch (e) {
      final failure = classifyBootstrapError(
        e,
        host: profile.host,
        port: profile.port,
        username: profile.username,
      );
      debugPrint(
        '[Bootstrap] local key install FAILED: code=${failure.errorCode} '
        'message=${failure.errorMessage}',
      );
      return failure;
    } finally {
      try {
        client?.close();
      } catch (_) {}
    }
  }

  /// Общая проверка host key для всех видов bootstrap-подключений:
  /// логирует fingerprint и автоматически обновляет сохранённый ключ.
  Future<bool> _onVerifyHostKey(
    ServerProfile profile,
    String type,
    Uint8List fingerprint,
  ) async {
    final hostKeyStore = HostKeyStore();
    final savedFingerprint =
        await hostKeyStore.readHostKey(profile.host, profile.port);
    final fp = base64Encode(fingerprint);
    debugPrint(
      '[Bootstrap] Host key $type fingerprint=$fp '
      'host=${profile.host}:${profile.port}',
    );
    if (savedFingerprint != null && savedFingerprint != fp) {
      debugPrint(
        'Host key changed for ${profile.host}:${profile.port}: '
        '$savedFingerprint -> $fp',
      );
    }
    await hostKeyStore.saveHostKey(profile.host, profile.port, fp);
    return true;
  }

  /// Подключиться к серверу по паролю через dartssh2 (pure Dart, без sshpass).
  Future<SSHClient> _connectWithPassword(
    ServerProfile profile,
    String password,
  ) async {
    final resolved = await resolveHost(profile.host);
    debugPrint('[Bootstrap] Resolved to ${resolved.address.address}');
    final socket = await SSHSocket.connect(
      resolved.address.address,
      profile.port,
      timeout: const Duration(seconds: 15),
    );
    final client = SSHClient(
      socket,
      username: profile.username,
      identities: const [],
      onPasswordRequest: () => password,
      // Некоторые sshd (например OpenSSH 10.x с PasswordAuthentication no)
      // предлагают только keyboard-interactive (PAM-запрос пароля) —
      // отвечаем паролем на каждый промпт.
      onUserInfoRequest: (request) =>
          List.filled(request.prompts.length, password),
      // Показывает, какие методы аутентификации реально пробуются
      // (password -> keyboard-interactive -> none) и что отвечает сервер.
      printDebug: (msg) => debugPrint('[Bootstrap-SSH] $msg'),
      onVerifyHostKey: (type, fingerprint) =>
          _onVerifyHostKey(profile, type, fingerprint),
    );
    try {
      await client.authenticated;
      return client;
    } catch (_) {
      try {
        client.close();
      } catch (_) {}
      rethrow;
    }
  }

  /// Выполнить команду на сервере и дождаться завершения (stdout/stderr/exitCode).
  Future<_RemoteExecResult> _execCommand(
    SSHClient client,
    String command, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    // dartssh2 2.11: SSHClient.execute() навешивает обработчик channel requests
    // после ответа на exec — у быстрых команд `exit-status` может потеряться.
    // Поэтому печатаем маркер с $? последней строкой stdout (см. также
    // ssh_client_service.dart runCommand).
    const exitMarker = '__SOLAGENT_EXIT_CODE__=';
    final wrappedCommand = '$command\n'
        '__solagent_rc=\$?\n'
        'printf "\\n$exitMarker%s\\n" "\$__solagent_rc"';
    final session = await client.execute(wrappedCommand);
    final stdoutBytes = <int>[];
    final stderrBytes = <int>[];
    final stdoutDone = Completer<void>();
    final stderrDone = Completer<void>();
    final stdoutSub = session.stdout.listen(
      stdoutBytes.addAll,
      onDone: () {
        if (!stdoutDone.isCompleted) stdoutDone.complete();
      },
    );
    final stderrSub = session.stderr.listen(
      stderrBytes.addAll,
      onDone: () {
        if (!stderrDone.isCompleted) stderrDone.complete();
      },
    );
    unawaited(session.stdin.close().catchError((_) {}));
    try {
      await session.done.timeout(
        timeout,
        onTimeout: () {
          session.close();
          throw const SshBootstrapException(
            code: SshErrorCode.timeout,
            rawMessage: 'authorized_keys command timeout',
          );
        },
      );
      // Дожидаемся доставки буферизованных data/EOF событий потокам
      // (dartssh2 может завершить канал раньше, чем listener их получит).
      try {
        await Future.wait([stdoutDone.future, stderrDone.future])
            .timeout(const Duration(seconds: 2));
      } on TimeoutException catch (_) {}
      final rawStdout = utf8.decode(stdoutBytes, allowMalformed: true);
      int? markedExit;
      var cleanStdout = rawStdout;
      final markerIdx = rawStdout.lastIndexOf(exitMarker);
      if (markerIdx != -1) {
        var cut = markerIdx;
        if (cut > 0 && rawStdout[cut - 1] == '\n') cut -= 1;
        cleanStdout = rawStdout.substring(0, cut);
        final afterMarker = rawStdout.substring(markerIdx + exitMarker.length);
        final lineEnd = afterMarker.indexOf('\n');
        final codeStr = (lineEnd == -1
                ? afterMarker
                : afterMarker.substring(0, lineEnd))
            .trim();
        markedExit = int.tryParse(codeStr);
      }
      return _RemoteExecResult(
        stdout: cleanStdout,
        stderr: utf8.decode(stderrBytes, allowMalformed: true),
        exitCode: markedExit ?? session.exitCode,
      );
    } finally {
      await stdoutSub.cancel();
      await stderrSub.cancel();
    }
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
        onVerifyHostKey: (type, fingerprint) =>
            _onVerifyHostKey(profile, type, fingerprint),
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

/// На Android/iOS нет локальных `~/.ssh/id_*` — без пароля bootstrap ключ
/// не установить, поэтому подсказка отличается от desktop.
bool get _isMobilePlatform => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Текст ошибки, когда ни пароль, ни локальные ключи не дали установить ключ.
@visibleForTesting
String passwordRequiredMessage({bool mobile = false}) {
  if (mobile) {
    return 'Введите пароль пользователя сервера: на телефоне нет локальных '
        'SSH-ключей (~/.ssh). Либо добавьте публичный ключ приложения на сервер '
        'вручную (меню сервера → «Публичный ключ»). Вход по паролю не '
        'выполнялся.';
  }
  return 'Введите пароль сервера или добавьте локальный SSH-ключ '
      '(~/.ssh/id_*) — вход по паролю не выполнялся.';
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

/// Классифицировать ошибку подключения по паролю / установки ключа.
///
/// dartssh2 бросает `SSHError`-объекты (`SSHAuthFailError`, `SSHHandshakeError`,
/// `SSHSocketError` и др.), которые не являются `Exception`, поэтому функция
/// принимает `Object` и проверяет типы явно.
@visibleForTesting
SshBootstrapResult classifyBootstrapError(
  Object error, {
  required String host,
  required int port,
  String? username,
}) {
  if (error is SSHAuthFailError) {
    final user = (username == null || username.isEmpty) ? '<user>' : username;
    return SshBootstrapResult.failure(
      code: SshErrorCode.bootstrapAuthFailed,
      message: 'Сервер отклонил пароль или не пустил пользователя «$user» '
          '(${error.toString()}). Проверьте: пользователь существует и ему '
          'задан пароль (на сервере: sudo passwd $user), пароль не заблокирован '
          '(passwd -S $user → L: разблокировать sudo passwd -u $user), вход '
          'по паролю/PAM разрешён (PasswordAuthentication / '
          'KbdInteractiveAuthentication). Проверка с ПК: ssh -o '
          'PubkeyAuthentication=no '
          '-o PreferredAuthentications=keyboard-interactive $user@$host true',
    );
  }
  if (error is SshException) {
    return SshBootstrapResult.failure(
      code: error.code,
      message: error.rawMessage ?? error.toString(),
    );
  }
  final es = error.toString().toLowerCase();
  if (es.contains('no address associated') ||
      es.contains('host lookup') ||
      es.contains('name or service not known') ||
      es.contains('failed host lookup')) {
    return SshBootstrapResult.failure(
      code: SshErrorCode.bootstrapFailed,
      message:
          'Не удалось разрешить hostname: $host. Проверьте подключение к интернету.',
    );
  }
  if (es.contains('connection refused') ||
      es.contains('timed out') ||
      es.contains('no route to host') ||
      es.contains('network is unreachable')) {
    return SshBootstrapResult.failure(
      code: SshErrorCode.bootstrapFailed,
      message: 'Не удалось подключиться к $host:$port: '
          '${_truncate(_sanitizeSocketError(error))}',
    );
  }
  return SshBootstrapResult.failure(
    code: SshErrorCode.bootstrapFailed,
    message: _truncate(_sanitizeSocketError(error)),
  );
}

/// Убрать из текста SocketException вводящий в заблуждение `port = N`:
/// Dart VM при ошибках сокета пишет туда локальный эфемерный порт
/// (socket_patch.dart: reportError -> localPort), а не целевой порт.
String _sanitizeSocketError(Object error) {
  return error.toString().replaceAll(RegExp(r', port = \d+'), '');
}

/// Результат выполнения удалённой команды через dartssh2.
class _RemoteExecResult {
  final String stdout;
  final String stderr;
  final int? exitCode;

  const _RemoteExecResult({
    required this.stdout,
    required this.stderr,
    required this.exitCode,
  });
}

/// Обрезать длинный вывод для показа в UI.
String _truncate(String value, {int maxLength = 500}) {
  final trimmed = value.trim();
  if (trimmed.length <= maxLength) return trimmed;
  return '${trimmed.substring(0, maxLength)}…';
}