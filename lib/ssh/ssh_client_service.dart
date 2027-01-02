import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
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
  AppLocalizations get _l10n {
    final ctx = _localizationContext;
    assert(
      ctx != null,
      'SshClientService.setLocalizationContext() must be called before '
      'creating any SshClientService instances.',
    );
    return AppLocalizations.of(ctx!);
  }

  // Static context for localization lookup without BuildContext
  static BuildContext? _localizationContext;

  /// Set the localization context for static localization lookup.
  /// Call this once during app initialization.
  static void setLocalizationContext(BuildContext context) {
    _localizationContext = context;
  }

  SshClientService();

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
          rawMessage: _l10n.sshAuthFailed,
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
              _l10n.sshHostnameResolveFailed(profile.host),
        );
      }
      throw SshConnectionException(
        code: SshErrorCode.external,
        rawMessage: _l10n.sshConnectionError(e.toString()),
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
          rawMessage: _l10n.sshKeyParseFailed,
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
          rawMessage: _l10n.sshAuthFailedUser,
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
        rawMessage: _l10n.sshConnectionError(e.toString()),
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
              _l10n.sshHostnameResolveFailed(profile.host),
        );
      }

      throw SshConnectionException(
        code: SshErrorCode.external,
        rawMessage: _l10n.sshConnectionError(e.toString()),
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
  ///   выводе в stdout/stderr). По умолчанию 300 секунд: долгие операции
  ///   (скачивание образов/архивов, apt install) могут не печатать вывод
  ///   десятки секунд, и прежние 60 с их обрывали.
  /// Если в течение [idleTimeout] нет вывода — сессия закрывается и
  /// выбрасывается [SshConnectionException] с кодом [SshErrorCode.timeout].
  Future<SshCommandResult> runCommand(
    String cmd, {
    Duration idleTimeout = const Duration(seconds: 300),
  }) async {
    if (_client == null || _state != SshConnectionState.connected) {
      throw SshConnectionException(
        code: SshErrorCode.connectionFailed,
        rawMessage: 'Not connected',
      );
    }

    // dartssh2 2.11: SSHClient.execute() создаёт SSHSession (и навешивает
    // обработчик channel requests) только ПОСЛЕ ответа на exec. Для быстрых
    // команд (например `mysql --version`, `false`) запрос `exit-status` может
    // прийти раньше и потеряться → session.exitCode == null. Поэтому печатаем
    // в stdout маркер с реальным $? последней строкой и парсим его.
    const exitMarker = '__SOLAGENT_EXIT_CODE__=';
    final wrappedCmd = '$cmd\n'
        '__solagent_rc=\$?\n'
        'printf "\\n$exitMarker%s\\n" "\$__solagent_rc"';

    final session = await _client!.execute(wrappedCmd);

    final stdoutBytes = <int>[];
    final stderrBytes = <int>[];
    final stdoutDone = Completer<void>();
    final stderrDone = Completer<void>();
    final finished = Completer<void>();
    Timer? idleTimer;
    bool completed = false;
    bool timedOut = false;
    StreamSubscription<List<int>>? stdoutSub;
    StreamSubscription<List<int>>? stderrSub;

    void finish() {
      if (!finished.isCompleted) finished.complete();
    }

    void onIdleTimeout() {
      if (completed) return;
      completed = true;
      timedOut = true;
      session.close();
      stdoutSub?.cancel();
      stderrSub?.cancel();
      finish();
    }

    void resetIdle() {
      idleTimer?.cancel();
      idleTimer = Timer(idleTimeout, onIdleTimeout);
    }

    stdoutSub = session.stdout.listen(
      (data) {
        if (completed) return;
        stdoutBytes.addAll(data);
        resetIdle();
      },
      onError: (e) {
        if (!completed) debugPrint('[SSH] stdout error: $e');
      },
      onDone: () {
        idleTimer?.cancel();
        if (!stdoutDone.isCompleted) stdoutDone.complete();
      },
    );

    stderrSub = session.stderr.listen(
      (data) {
        if (completed) return;
        stderrBytes.addAll(data);
        resetIdle();
      },
      onError: (e) {
        if (!completed) debugPrint('[SSH] stderr error: $e');
      },
      onDone: () {
        idleTimer?.cancel();
        if (!stderrDone.isCompleted) stderrDone.complete();
      },
    );

    // Отправляем EOF в stdin, чтобы интерактивные команды (unzip без -o,
    // read, запрос пароля и т.п.) не висели в ожидании ввода. ВАЖНО: не ждать
    // завершения close() — у dartssh2 он может не завершаться до закрытия канала.
    unawaited(session.stdin.close().catchError((_) {}));

    resetIdle();
    session.done.then((_) => finish(), onError: (_) => finish());

    try {
      await finished.future;
      if (timedOut) {
        throw SshConnectionException(
          code: SshErrorCode.timeout,
          rawMessage: 'Command idle timeout (${idleTimeout.inSeconds}s): $cmd',
        );
      }

      // dartssh2 может закрыть канал раньше, чем слушатели получат
      // буферизованные data/EOF события. Дожидаемся завершения потоков,
      // иначе маркер exit code ещё не в stdoutBytes.
      try {
        await Future.wait([stdoutDone.future, stderrDone.future])
            .timeout(const Duration(seconds: 2));
      } on TimeoutException catch (_) {
        // Поток не закрылся — используем то, что успели получить.
      }

      // Достаём exit code из маркера в stdout (см. wrappedCmd выше).
      final rawStdout = String.fromCharCodes(stdoutBytes);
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

      // Fallback на SSH exit-status (может быть null из-за гонки dartssh2).
      final exitCode = markedExit ?? session.exitCode ?? 0;

      return SshCommandResult(
        stdout: cleanStdout,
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
