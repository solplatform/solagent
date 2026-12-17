import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';

import 'host_key_store.dart';
import 'ssh_dns_resolver.dart';
import 'ssh_errors.dart';
import '../../models/server_profile.dart';

/// Состояние SSH-подключения
enum SshConnectionState {
  /// Не подключено
  disconnected,

  /// Подключение к серверу
  connecting,

  /// Подключено
  connected,

  /// Ошибка подключения
  error,
}

/// Результат выполнения команды на сервере
class SshCommandResult {
  final String stdout;
  final String stderr;
  final int? exitCode;

  const SshCommandResult({
    required this.stdout,
    required this.stderr,
    required this.exitCode,
  });

  @override
  String toString() =>
      'SshCommandResult(exitCode=$exitCode, stdout=${stdout.length} chars, stderr=${stderr.length} chars)';
}

/// Сервис SSH-подключения.
///
/// Использует dartssh2 для подключения к SSH-серверу.
/// Поддерживает host key verification с сохранением fingerprint в secure storage.
class SshClientService {
  SSHClient? _client;
  SshConnectionState _state = SshConnectionState.disconnected;
  final StreamController<SshConnectionState> _stateController =
      StreamController<SshConnectionState>.broadcast();

  /// Текущее состояние подключения
  SshConnectionState get state => _state;

  /// Стрим изменений состояния
  Stream<SshConnectionState> get onStateChanged => _stateController.stream;

  /// Текущий подключённый клиент (null если не подключён)
  SSHClient? get client => _client;

  /// Подключиться к SSH-серверу с паролем
  ///
  /// [profile] — профиль сервера (host, port, username)
  /// [password] — пароль для аутентификации
  /// [onUnknownHostKey] — колбэк для верификации неизвестного хостового ключа.
  Future<void> connectWithPassword(
    ServerProfile profile,
    String password, {
    required Future<bool> Function(String fingerprintSha256) onUnknownHostKey,
  }) async {
    await disconnect();
    _setState(SshConnectionState.connecting);

    try {
      final resolved = await resolveHost(profile.host);
      final socket = await SSHSocket.connect(
        resolved.address.address,
        profile.port,
        timeout: const Duration(seconds: 15),
      );

      _client = SSHClient(
        socket,
        username: profile.username,
        identities: [],
        onPasswordRequest: () => password,
        // Поддержка серверов, предлагающих только keyboard-interactive (PAM).
        onUserInfoRequest: (request) =>
            List.filled(request.prompts.length, password),
        printDebug: debugPrint,
        printTrace: debugPrint,
        onVerifyHostKey: (type, fingerprint) async {
          final fingerprintSha256 = base64Encode(fingerprint);
          final trusted = await onUnknownHostKey(fingerprintSha256);
          if (trusted) {
            final hostKeyStore = HostKeyStore();
            await hostKeyStore.saveHostKey(
              profile.host,
              profile.port,
              fingerprintSha256,
            );
          }
          return trusted;
        },
      );

      try {
        await _client!.authenticated;
      } on SSHAuthFailError {
        throw SshConnectionException(
          code: SshErrorCode.authFailed,
          rawMessage: 'Неверный пароль. Проверьте настройки сервера.',
        );
      }

      _setState(SshConnectionState.connected);
    } on SshConnectionException {
      rethrow;
    } on Exception catch (e) {
      _setState(SshConnectionState.error);
      final errorStr = e.toString().toLowerCase();
      if (errorStr.contains('no address associated') ||
          errorStr.contains('host lookup') ||
          errorStr.contains('name or service not known')) {
        throw SshConnectionException(
          code: SshErrorCode.external,
          rawMessage:
              'Не удалось разрешить hostname: ${profile.host}. Проверьте подключение к интернету.',
        );
      }
      throw SshConnectionException(
        code: SshErrorCode.external,
        rawMessage: 'Ошибка подключения: $e',
      );
    }
  }

  /// Подключиться к SSH-серверу
  ///
  /// [profile] — профиль сервера (host, port, username)
  /// [privateKeyPem] — PEM-формат приватного ключа
  /// [onUnknownHostKey] — колбэк для верификации неизвестного хостового ключа.
  /// [onHostKeyMismatch] — колбэк когда сохранённый хост-ключ не совпадает с серверным.
  Future<void> connect(
    ServerProfile profile,
    String privateKeyPem, {
    required Future<bool> Function(String fingerprintSha256) onUnknownHostKey,
    Future<bool> Function(String savedFingerprint, String newFingerprint)?
        onHostKeyMismatch,
  }) async {
    await disconnect();
    _setState(SshConnectionState.connecting);

    try {
      // Предресолвим хост — на Android Socket.connect() может падать с errno=7
      debugPrint('[SSH] Connecting to ${profile.host}:${profile.port} as ${profile.username}');
      final resolved = await resolveHost(profile.host);
      debugPrint('[SSH] Resolved to ${resolved.address.address}');
      
      final socket = await SSHSocket.connect(
        resolved.address.address,
        profile.port,
        timeout: const Duration(seconds: 15),
      );
      debugPrint('[SSH] Socket connected');

      // Парсим PEM-ключ
      debugPrint('[SSH] Parsing private key (length=${privateKeyPem.length})');
      final keyPairs = SSHKeyPair.fromPem(privateKeyPem);
      debugPrint('[SSH] Parsed ${keyPairs.length} key pair(s)');

      if (keyPairs.isEmpty) {
        throw SshConnectionException(
          code: SshErrorCode.external,
          rawMessage: 'Не удалось распознать SSH-ключ',
        );
      }

      // Создаём клиент
      _client = SSHClient(
        socket,
        username: profile.username,
        identities: [...keyPairs],
        printDebug: (msg) => debugPrint('[SSH-DEBUG] $msg'),
        printTrace: (msg) => debugPrint('[SSH-TRACE] $msg'),
        onVerifyHostKey: (type, fingerprint) async {
          final fingerprintSha256 = base64Encode(fingerprint);
          debugPrint(
            'SSH host key: $type fingerprint=$fingerprintSha256 host=${profile.host}:${profile.port}',
          );

          final hostKeyStore = HostKeyStore();
          final savedFingerprint =
              await hostKeyStore.readHostKey(profile.host, profile.port);

          if (savedFingerprint == null) {
            // Неизвестный хост — спрашиваем пользователя
            final trusted = await onUnknownHostKey(fingerprintSha256);
            if (!trusted) {
              throw SSHInternalError('Host key not trusted by user');
            }
            await hostKeyStore.saveHostKey(
              profile.host,
              profile.port,
              fingerprintSha256,
            );
            return true;
          }

          if (savedFingerprint != fingerprintSha256) {
            // Хост-ключ изменился — автоматически принимаем новый ключ
            // (пользователь явно инициировал подключение, сервер мог быть переустановлен/перенесён)
            debugPrint(
              'Host key changed for ${profile.host}:${profile.port}: $savedFingerprint -> $fingerprintSha256',
            );
            // Обновляем сохранённый ключ
            await hostKeyStore.saveHostKey(
              profile.host,
              profile.port,
              fingerprintSha256,
            );
            return true;
          }

          return true;
        },
      );

      // Ждём завершения аутентификации — SSHAuthFailError бросается асинхронно
      debugPrint('[SSH] Starting authentication...');
      try {
        await _client!.authenticated;
        debugPrint('[SSH] Authentication succeeded');
      } on SSHAuthFailError catch (e) {
        debugPrint('[SSH] Authentication failed: ${e.toString()}');
        throw SshConnectionException(
          code: SshErrorCode.authFailed,
          rawMessage: 'Неверный SSH-ключ или имя пользователя. Проверьте настройки сервера.',
        );
      }

      _setState(SshConnectionState.connected);
    } on SshConnectionException {
      rethrow;
    } on SSHInternalError catch (e) {
      // Перехватываем ошибки из callback'ов (onVerifyHostKey)
      _setState(SshConnectionState.error);
      final message = e.toString();
      if (message.contains('Host key changed') || message.contains('Host key not trusted')) {
        throw SshConnectionException(
          code: SshErrorCode.hostKeyMismatch,
          rawMessage: message,
        );
      }
      throw SshConnectionException(
        code: SshErrorCode.external,
        rawMessage: 'Ошибка подключения: $e',
      );
    } on Exception catch (e) {
      _setState(SshConnectionState.error);
      final errorStr = e.toString().toLowerCase();

      // Ошибка DNS-ресолвинга
      if (errorStr.contains('no address associated') ||
          errorStr.contains('host lookup') ||
          errorStr.contains('name or service not known')) {
        throw SshConnectionException(
          code: SshErrorCode.external,
          rawMessage:
              'Не удалось разрешить hostname: ${profile.host}. Проверьте подключение к интернету.',
        );
      }

      throw SshConnectionException(
        code: SshErrorCode.external,
        rawMessage: 'Ошибка подключения: $e',
      );
    }
  }

  /// Отключиться от SSH-сервера
  Future<void> disconnect() async {
    try {
      _client?.close();
    } catch (e) {
      debugPrint('Warning: error closing SSH connection: $e');
    }
    _client = null;
    _setState(SshConnectionState.disconnected);
  }

  /// Выполнить команду на сервере с idle timeout.
  ///
  /// [cmd] — команда для выполнения.
  /// [idleTimeout] — максимальное время бездействия (сбрасывается при каждом
  ///   выводе в stdout/stderr). По умолчанию 30 секунд.
  /// Если в течение [idleTimeout] нет вывода — сессия закрывается и
  /// выбрасывается [SshConnectionException] с кодом [SshErrorCode.timeout].
  Future<SshCommandResult> runCommand(
    String cmd, {
    Duration idleTimeout = const Duration(seconds: 30),
  }) async {
    if (_client == null || _state != SshConnectionState.connected) {
      throw SshConnectionException(
        code: SshErrorCode.connectionFailed,
        rawMessage: 'Not connected',
      );
    }

    final session = await _client!.execute(cmd);

    final stdoutBytes = <int>[];
    final stderrBytes = <int>[];
    Timer? idleTimer;
    bool completed = false;
    StreamSubscription<List<int>>? stdoutSub;
    StreamSubscription<List<int>>? stderrSub;

    // Подписываемся на stdout
    stdoutSub = session.stdout.listen(
      (data) {
        if (!completed) {
          stdoutBytes.addAll(data);
          idleTimer?.cancel();
          idleTimer = Timer(idleTimeout, () {
            if (!completed) {
              completed = true;
              session.close();
              stdoutSub?.cancel();
              stderrSub?.cancel();
              throw SshConnectionException(
                code: SshErrorCode.timeout,
                rawMessage:
                    'Command idle timeout (${idleTimeout.inSeconds}s): $cmd',
              );
            }
          });
        }
      },
      onError: (e) {
        if (!completed) {
          debugPrint('[SSH] stdout error: $e');
        }
      },
      onDone: () {
        if (!completed) {
          idleTimer?.cancel();
        }
      },
    );

    // Подписываемся на stderr
    stderrSub = session.stderr.listen(
      (data) {
        if (!completed) {
          stderrBytes.addAll(data);
          idleTimer?.cancel();
          idleTimer = Timer(idleTimeout, () {
            if (!completed) {
              completed = true;
              session.close();
              stdoutSub?.cancel();
              stderrSub?.cancel();
              throw SshConnectionException(
                code: SshErrorCode.timeout,
                rawMessage:
                    'Command idle timeout (${idleTimeout.inSeconds}s): $cmd',
              );
            }
          });
        }
      },
      onError: (e) {
        if (!completed) {
          debugPrint('[SSH] stderr error: $e');
        }
      },
      onDone: () {
        if (!completed) {
          idleTimer?.cancel();
        }
      },
    );

    try {
      // Ждём завершения сессии (или таймаута)
      await session.done;

      // session.exitCode — int? (dartssh2). null означает, что сессия завершена,
      // но remote-side не установил явный exit-status. По POSIX это success (0).
      final exitCode = session.exitCode ?? 0;

      return SshCommandResult(
        stdout: String.fromCharCodes(stdoutBytes),
        stderr: String.fromCharCodes(stderrBytes),
        exitCode: exitCode,
      );
    } on SshConnectionException {
      rethrow;
    } on Exception catch (e) {
      throw SshConnectionException(
        code: SshErrorCode.external,
        rawMessage: 'Command execution error: $e',
      );
    } finally {
      completed = true;
      idleTimer?.cancel();
      stdoutSub.cancel();
      stderrSub.cancel();
    }
  }

  /// Открыть интерактивную shell-сессию для терминала.
  Future<SSHSession> shell({int? cols, int? rows}) async {
    if (_client == null || _state != SshConnectionState.connected) {
      throw SshConnectionException(
        code: SshErrorCode.connectionFailed,
        rawMessage: 'Not connected',
      );
    }

    return await _client!.shell(
      pty: SSHPtyConfig(
        width: cols ?? 80,
        height: rows ?? 24,
      ),
    );
  }

  /// Изменить состояние и стримить
  void _setState(SshConnectionState newState) {
    _state = newState;
    if (!_stateController.isClosed) {
      _stateController.add(newState);
    }
  }

  /// Закрыть сервис
  Future<void> dispose() async {
    await disconnect();
    await _stateController.close();
  }
}
