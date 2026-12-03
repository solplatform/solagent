import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';

import 'host_key_store.dart';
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
///
/// Это заготовка для Фазы 4 (tools). В UI не используется напрямую —
/// вместо этого используется ServerTerminalScreen.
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

  /// Подключиться к SSH-серверу
  ///
  /// [profile] — профиль сервера (host, port, username)
  /// [privateKeyPem] — PEM-формат приватного ключа
  /// [onUnknownHostKey] — колбэк для верификации неизвестного хостового ключа.
  ///   Возвращает true (доверить) или false (отклонить).
  Future<void> connect(
    ServerProfile profile,
    String privateKeyPem, {
    required Future<bool> Function(String fingerprintSha256) onUnknownHostKey,
  }) async {
    // Закрываем предыдущее подключение если есть
    await disconnect();

    _setState(SshConnectionState.connecting);

    try {
      // Создаём сокет
      final socket = await SSHSocket.connect(
        profile.host,
        profile.port,
        timeout: const Duration(seconds: 15),
      );

      // Парсим PEM-ключ
      final keyPairs = SSHKeyPair.fromPem(privateKeyPem);
      final identity = keyPairs.isNotEmpty ? keyPairs.first : null;

      if (identity == null) {
        throw SshConnectionException(
          code: SshErrorCode.external,
          rawMessage: 'Failed to parse SSH private key',
        );
      }

      // Создаём клиент
      _client = SSHClient(
        socket,
        username: profile.username,
        identities: [identity],
        // Host key verification callback
        onVerifyHostKey: (type, fingerprint) async {
          final fingerprintSha256 = base64Encode(fingerprint);
          debugPrint(
            'SSH host key: $type fingerprint=$fingerprintSha256 host=${profile.host}:${profile.port}',
          );

          // Проверяем сохранённый ключ
          final hostKeyStore = HostKeyStore();
          final savedFingerprint =
              await hostKeyStore.readHostKey(profile.host, profile.port);

          if (savedFingerprint == null) {
            // Неизвестный хост — вызываем колбэк для верификации
            final trusted = await onUnknownHostKey(fingerprintSha256);
            if (!trusted) {
              throw SshConnectionException(
                code: SshErrorCode.hostKeyNotTrusted,
                rawMessage: 'Host key not trusted by user',
              );
            }
            // Сохраняем доверенный ключ
            await hostKeyStore.saveHostKey(
              profile.host,
              profile.port,
              fingerprintSha256,
            );
            return true;
          }

          // Есть сохранённый ключ — проверяем совпадение
          if (savedFingerprint != fingerprintSha256) {
            throw SshConnectionException(
              code: SshErrorCode.hostKeyMismatch,
              rawMessage:
                  'Host key mismatch: expected=$savedFingerprint, got=$fingerprintSha256',
            );
          }

          // Ключ совпадает — доверяем
          return true;
        },
        authTimeout: const Duration(seconds: 15),
        handshakeTimeout: const Duration(seconds: 15),
        // Не отключаем верификацию — это небезопасно
        disableHostkeyVerification: false,
      );

      _setState(SshConnectionState.connected);
    } on SshConnectionException {
      // Перебрасываем — это наши исключения
      rethrow;
    } on Exception catch (e) {
      _setState(SshConnectionState.error);
      // Пытаемся определить тип ошибки
      final errorStr = e.toString().toLowerCase();
      if (errorStr.contains('auth') ||
          errorStr.contains('password') ||
          errorStr.contains('publickey')) {
        throw SshConnectionException(
          code: SshErrorCode.authFailed,
          rawMessage: e.toString(),
        );
      }
      throw SshConnectionException(
        code: SshErrorCode.external,
        rawMessage: 'Connection error: $e',
      );
    }
  }

  /// Отключиться от SSH-сервера
  Future<void> disconnect() async {
    try {
      await _client?.close();
    } catch (e) {
      debugPrint('Warning: error closing SSH connection: $e');
    }
    _client = null;
    _setState(SshConnectionState.disconnected);
  }

  /// Выполнить команду на сервере
  ///
  /// Это заготовка для Фазы 4 (tools). В UI не используется.
  /// Для терминала используйте [shell].
  Future<SshCommandResult> runCommand(String cmd) async {
    if (_client == null || _state != SshConnectionState.connected) {
      throw SshConnectionException(
        code: SshErrorCode.connectionFailed,
        rawMessage: 'Not connected',
      );
    }

    try {
      final session = await _client!.execute(cmd);
      // Собираем stdout/stderr
      final stdoutBytes = <int>[];
      final stderrBytes = <int>[];
      await for (final data in session.stdout) {
        stdoutBytes.addAll(data);
      }
      await for (final data in session.stderr) {
        stderrBytes.addAll(data);
      }
      final exitCode = session.exitCode;

      return SshCommandResult(
        stdout: String.fromCharCodes(stdoutBytes),
        stderr: String.fromCharCodes(stderrBytes),
        exitCode: exitCode,
      );
    } on Exception catch (e) {
      throw SshConnectionException(
        code: SshErrorCode.external,
        rawMessage: 'Command execution error: $e',
      );
    }
  }

  /// Открыть интерактивную shell-сессию для терминала.
  ///
  /// Возвращает [SSHSession] для чтения stdout и записи stdin.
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
