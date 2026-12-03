import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import '../../l10n/l10n.dart';
import '../../ssh/host_key_store.dart';
import '../../ssh/key_storage.dart';
import '../../ssh/ssh_client_service.dart';
import '../../ssh/ssh_errors.dart';
import '../../models/server_profile.dart';

/// Экран терминала SSH-подключения.
///
/// Принимает ServerProfile, SshKeyStorage, HostKeyStore.
/// Подключается к серверу, открывает shell-сессию и рендерит xterm.
class ServerTerminalScreen extends StatefulWidget {
  final ServerProfile profile;
  final SshKeyStorage keyStorage;
  final HostKeyStore hostKeyStore;

  const ServerTerminalScreen({
    super.key,
    required this.profile,
    required this.keyStorage,
    required this.hostKeyStore,
  });

  @override
  State<ServerTerminalScreen> createState() => _ServerTerminalScreenState();
}

class _ServerTerminalScreenState extends State<ServerTerminalScreen>
    with WidgetsBindingObserver {
  late final SshClientService _sshService;
  late final Terminal _terminal;
  SSHSession? _session;
  SshConnectionState _connectionState = SshConnectionState.disconnected;
  String? _errorMessage;
  String? _privateKey;
  Timer? _resizeTimer;

  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _sshService = SshClientService();
    _terminal = Terminal(
      onOutput: _onTerminalOutput,
      onResize: _onTerminalResize,
    );

    WidgetsBinding.instance.addObserver(this);

    _sshService.onStateChanged.listen((state) {
      if (mounted) {
        setState(() => _connectionState = state);
        // После успешного подключения открываем shell
        if (state == SshConnectionState.connected) {
          _openShell();
        }
      }
    });

    _loadAndConnect();
  }

  /// Загрузить приватный ключ и подключиться
  Future<void> _loadAndConnect() async {
    try {
      final pem = await widget.keyStorage.readPrivateKey(widget.profile.keyId);
      if (pem == null || pem.isEmpty) {
        if (mounted) {
          final l10n = AppLocalizations.of(context)!;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.errorKeyNotFound),
              backgroundColor: Colors.red.shade700,
              action: SnackBarAction(
                label: l10n.cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          );
        }
        return;
      }

      // Сохраняем ключ в память (best-effort, будет затёрт в dispose)
      _privateKey = pem;

      await _connectWithKey(pem);
    } on SshKeyStorageException catch (e) {
      if (mounted) {
        _showErrorSnackBar(e);
      }
    } catch (e) {
      if (mounted) {
        _showErrorSnackBar(
          SshKeyStorageException(
            code: SshErrorCode.external,
            rawMessage: e.toString(),
          ),
        );
      }
    }
  }

  /// Подключиться с приватным ключом
  Future<void> _connectWithKey(String pem) async {
    try {
      await _sshService.connect(
        widget.profile,
        pem,
        onUnknownHostKey: _handleUnknownHostKey,
      );
    } on SshConnectionException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.rawMessage);
        _showErrorSnackBar(e);
      }
    } on Exception catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
        _showErrorSnackBar(
          SshConnectionException(
            code: SshErrorCode.external,
            rawMessage: e.toString(),
          ),
        );
      }
    }
  }

  /// Обработка неизвестного хостового ключа
  Future<bool> _handleUnknownHostKey(String fingerprintSha256) async {
    if (!mounted) return false;

    final l10n = AppLocalizations.of(context)!;

    final trusted = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.hostKeyDialogTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.hostKeyDialogFingerprintLabel,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  fingerprintSha256,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.hostKeyDialogMessage,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.hostKeyDialogCancelButton),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(l10n.hostKeyDialogTrustButton),
              ),
            ],
          ),
        ) ??
        false;

    return trusted;
  }

  /// Показать SnackBar с ошибкой
  void _showErrorSnackBar(SshException e) {
    if (!mounted) return;

    final l10n = AppLocalizations.of(context)!;

    late String title;
    late String? detail;

    switch (e.code) {
      case SshErrorCode.hostKeyNotTrusted:
        title = l10n.errorHostKeyNotTrusted;
        detail = e.rawMessage;
        break;
      case SshErrorCode.hostKeyMismatch:
        title = l10n.errorHostKeyMismatch;
        detail = e.rawMessage;
        break;
      case SshErrorCode.connectionFailed:
        title = l10n.errorConnectionFailed;
        detail = e.rawMessage;
        break;
      case SshErrorCode.authFailed:
        title = l10n.errorAuthFailed;
        detail = e.rawMessage;
        break;
      case SshErrorCode.keyNotFound:
        title = l10n.errorKeyNotFound;
        detail = e.rawMessage;
        break;
      case SshErrorCode.bootstrapFailed:
      case SshErrorCode.bootstrapAuthFailed:
      case SshErrorCode.bootstrapVerifyFailed:
      case SshErrorCode.passwordRequired:
      case SshErrorCode.bootstrapServerNoPasswordAuth:
        title = l10n.bootstrapFailedTitle;
        detail = e.rawMessage;
        break;
      case SshErrorCode.external:
        title = l10n.terminalError;
        detail = e.rawMessage;
        break;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (detail != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  detail,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
        backgroundColor: Colors.red.shade700,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: l10n.terminalRetryButton,
          onPressed: _retryConnect,
        ),
      ),
    );
  }

  /// Повторить подключение
  Future<void> _retryConnect() async {
    if (_privateKey != null) {
      await _connectWithKey(_privateKey!);
    }
  }

  /// Обработка выхода из терминала (пользователь вводит данные)
  void _onTerminalOutput(String data) {
    _session?.stdin.add(Uint8List.fromList(data.codeUnits));
  }

  /// Обработка resize терминала
  void _onTerminalResize(
    int width,
    int height,
    int pixelWidth,
    int pixelHeight,
  ) {
    // Периодически отправляем resize
    _resizeTimer?.cancel();
    _resizeTimer = Timer(const Duration(milliseconds: 500), () {
      final resizeCmd = '\x1b[8;${height};${width}t';
      _session?.stdin.add(Uint8List.fromList(resizeCmd.codeUnits));
    });
  }

  /// Подписаться на stdout сессии
  void _subscribeToSession(SSHSession session) {
    _session = session;

    // Подписываемся на stdout
    session.stdout.listen((data) {
      if (mounted) {
        _terminal.write(String.fromCharCodes(data));
      }
    });

    // Подписываемся на stderr
    session.stderr.listen((data) {
      if (mounted) {
        _terminal.write(String.fromCharCodes(data));
      }
    });

    // Подписываемся на выход сессии
    session.done.then((_) {
      if (mounted) {
        setState(() => _connectionState = SshConnectionState.disconnected);
      }
    }).catchError((_) {
      if (mounted) {
        setState(() => _connectionState = SshConnectionState.error);
      }
    });
  }

  /// Подключиться и открыть shell
  Future<void> _openShell() async {
    try {
      final session = await _sshService.shell(cols: 80, rows: 24);
      if (mounted) {
        _subscribeToSession(session);
      }
    } on SshConnectionException catch (e) {
      if (mounted) {
        _showErrorSnackBar(e);
      }
    } on Exception catch (e) {
      if (mounted) {
        _showErrorSnackBar(
          SshConnectionException(
            code: SshErrorCode.external,
            rawMessage: e.toString(),
          ),
        );
      }
    }
  }

  @override
  void didChangeMetrics() {
    // Перезапуск shell при resize (простой подход)
    // В реальном приложении лучше использовать session.resize()
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _resizeTimer?.cancel();
    _focusNode.dispose();

    // Закрываем сессию и клиент
    _session?.stdin.close();
    _sshService.dispose();

    // Best-effort: затираем строку приватного ключа
    if (_privateKey != null) {
      _privateKey = '';
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    // Определяем статус
    late String statusText;
    late IconData statusIcon;
    late Color statusColor;

    switch (_connectionState) {
      case SshConnectionState.connecting:
        statusText = l10n.terminalConnecting;
        statusIcon = Icons.sync;
        statusColor = Colors.orange;
        break;
      case SshConnectionState.connected:
        statusText = l10n.terminalConnected;
        statusIcon = Icons.check_circle;
        statusColor = Colors.green;
        break;
      case SshConnectionState.disconnected:
        statusText = l10n.terminalDisconnected;
        statusIcon = Icons.cancel;
        statusColor = Colors.grey;
        break;
      case SshConnectionState.error:
        statusText = l10n.terminalError;
        statusIcon = Icons.error;
        statusColor = Colors.red;
        break;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.profile.label),
        centerTitle: true,
        actions: [
          // Статус
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(statusIcon, size: 16, color: statusColor),
                const SizedBox(width: 4),
                Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 12,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
          // Кнопка отключения
          if (_connectionState == SshConnectionState.connected)
            IconButton(
              icon: const Icon(Icons.exit_to_app),
              tooltip: l10n.terminalDisconnectButton,
              onPressed: _disconnect,
            ),
          // Кнопка повторного подключения
          if (_connectionState == SshConnectionState.error ||
              _connectionState == SshConnectionState.disconnected)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: l10n.terminalRetryButton,
              onPressed: _retryConnect,
            ),
        ],
      ),
      body: _connectionState == SshConnectionState.connected
          ? Focus(
              autofocus: true,
              focusNode: _focusNode,
              child: TerminalView(
                _terminal,
                theme: TerminalThemes.defaultTheme,
                autoResize: true,
              ),
            )
          : Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    statusIcon,
                    size: 64,
                    color: statusColor,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    statusText,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.grey,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _connectionState == SshConnectionState.error ||
                            _connectionState == SshConnectionState.disconnected
                        ? _retryConnect
                        : null,
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.terminalRetryButton),
                  ),
                ],
              ),
            ),
    );
  }

  /// Отключиться
  Future<void> _disconnect() async {
    await _sshService.dispose();
    if (mounted) {
      setState(() {
        _connectionState = SshConnectionState.disconnected;
        _session = null;
      });
    }
  }
}
