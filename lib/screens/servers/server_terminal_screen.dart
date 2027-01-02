import 'dart:async';
import 'dart:convert';
import 'dart:io';


import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import 'package:dartssh2/dartssh2.dart';

import '../../l10n/l10n.dart';
import '../../ssh/host_key_store.dart';
import '../../ssh/key_storage.dart';
import '../../ssh/ssh_client_service.dart';
import '../../ssh/ssh_errors.dart';
import '../../models/server_profile.dart';
import '../tools/tools_debug_screen.dart';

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

  // Буферизация вывода до готовности TerminalView
  final _pendingOutput = StringBuffer();
  bool _viewReady = false;



  /// Записать вывод в терминал (с буферизацией до готовности view)
  void _writeOutput(String data) {
    if (_viewReady) {
      _terminal.write(data);
    } else {
      _pendingOutput.write(data);
    }
  }

  /// Скопировать весь вывод терминала в буфер обмена
  Future<void> _copyAll() async {
    try {
      final text = _terminal.buffer.getText();
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.terminalCopiedAll),
            backgroundColor: Colors.green.shade700,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } on Exception catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Copy failed: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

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
        final l10n = AppLocalizations.of(context);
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
        _showErrorSnackBar(_sanitizeStorageError(e));
      }
    }
  }

  /// Санитизировать ошибку secure storage.
  ///
  /// На Linux flutter_secure_storage может бросать ошибки libsecret,
  /// которые выглядят как SSH-ошибки (SSHAuthFailError).
  SshKeyStorageException _sanitizeStorageError(Object e) {
    final errorStr = e.toString().toLowerCase();
    if (errorStr.contains('libsecret') ||
        errorStr.contains('keyring') ||
        errorStr.contains('kwallet') ||
        errorStr.contains('all authentication methods failed')) {
      return SshKeyStorageException(
        code: SshErrorCode.libsecretNotInstalled,
        rawMessage: null,
      );
    }
    return SshKeyStorageException(
      code: SshErrorCode.external,
      rawMessage: e.toString(),
    );
  }

  /// Подключиться с приватным ключом
  Future<void> _connectWithKey(String pem) async {
    try {
      await _sshService.connect(
        widget.profile,
        pem,
        onUnknownHostKey: _handleUnknownHostKey,
        onHostKeyMismatch: _handleHostKeyMismatch,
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

    final l10n = AppLocalizations.of(context);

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

  /// Обработка изменения хостового ключа (сервер переустановлен/обновлён)
  Future<bool> _handleHostKeyMismatch(
    String savedFingerprint,
    String newFingerprint,
  ) async {
    if (!mounted) return false;

    final l10n = AppLocalizations.of(context);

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
                  newFingerprint,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.hostKeyDialogChangedMessage,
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

    final l10n = AppLocalizations.of(context);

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
      case SshErrorCode.timeout:
        title = l10n.terminalError;
        detail = e.rawMessage;
        break;
      case SshErrorCode.libsecretNotInstalled:
        title = l10n.serversStorageError;
        detail = l10n.serversStorageErrorHint;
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
    if (_session != null) {
      _session!.stdin.add(latin1.encode(data));
    }
  }

  /// Обработка resize терминала
  void _onTerminalResize(
    int width,
    int height,
    int pixelWidth,
    int pixelHeight,
  ) {
    // Активация view и отправка буферизованного вывода
    if (width > 0 && height > 0 && !_viewReady) {
      _viewReady = true;
      if (_pendingOutput.isNotEmpty) {
        _terminal.write(_pendingOutput.toString());
        _pendingOutput.clear();
      }
    }

    // Отправляем правильный PTY resize через SSH channel request
    _resizeTimer?.cancel();
    _resizeTimer = Timer(const Duration(milliseconds: 500), () {
      if (_session != null) {
        _session!.resizeTerminal(width, height, pixelWidth, pixelHeight);
      }
    });
  }

  /// Подписаться на stdout сессии
  void _subscribeToSession(SSHSession session) {
    _session = session;

    // Подписываемся на stdout — используем буферизованный вывод
    session.stdout.listen((data) {
      _writeOutput(utf8.decode(data));
    });

    // Подписываемся на stderr — используем буферизованный вывод
    session.stderr.listen((data) {
      _writeOutput(utf8.decode(data));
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

  /// Показать диалог импорта ключа
  void _showImportKeyDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import SSH Key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Paste your private key in OpenSSH format:\n\n'
              '-----BEGIN OPENSSH PRIVATE KEY-----\n'
              '...\n'
              '-----END OPENSSH PRIVATE KEY-----',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              maxLines: 8,
              decoration: const InputDecoration(
                hintText: 'Paste key here...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              final pem = controller.text.trim();
              if (pem.isEmpty) return;
              try {
                final id = widget.profile.keyId;
                await widget.keyStorage.importPrivateKey(id, pem);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Key imported successfully'),
                      backgroundColor: Colors.green,
                    ),
                  );
                  // Переподключаемся с новым ключом
                  setState(() => _connectionState = SshConnectionState.disconnected);
                  await _loadAndConnect();
                }
              } on Exception catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Import failed: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text('Import'),
          ),
        ],
      ),
    );
  }

  /// Подключиться и открыть shell
  Future<void> _openShell() async {
    try {
      final session = await _sshService.shell(cols: 80, rows: 24);
      _subscribeToSession(session);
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
    final l10n = AppLocalizations.of(context);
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
          // Кнопки навигации по истории команд (↑ ↓)
          if (_connectionState == SshConnectionState.connected) ...[
            IconButton(
              icon: const Icon(Icons.arrow_upward),
              tooltip: 'History up',
              onPressed: () => _terminal.keyInput(TerminalKey.arrowUp),
            ),
            IconButton(
              icon: const Icon(Icons.arrow_downward),
              tooltip: 'History down',
              onPressed: () => _terminal.keyInput(TerminalKey.arrowDown),
            ),
          ],
          // Кнопка открытия инструментов
          IconButton(
            icon: const Icon(Icons.construction),
            tooltip: l10n.toolsOpenButton,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (ctx) => ToolsDebugScreen(
                    profile: widget.profile,
                    sshService: _sshService,
                  ),
                ),
              );
            },
          ),
          // Кнопка копирования всего вывода
          IconButton(
            icon: const Icon(Icons.content_copy),
            tooltip: 'Copy all',
            onPressed: _copyAll,
          ),
          // Кнопка вставки из буфера
          if (_connectionState == SshConnectionState.connected)
            IconButton(
              icon: const Icon(Icons.paste),
              tooltip: 'Paste',
              onPressed: _paste,
            ),
          // Кнопка импорта ключа
          IconButton(
            icon: const Icon(Icons.import_export),
            tooltip: 'Import SSH key',
            onPressed: _showImportKeyDialog,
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
          ? _buildTerminalBody()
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

  bool get _isDesktop =>
      !kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);

  bool get _isMobile =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Desktop fallback: если xterm не видит printable keys через hardwareKeyboardOnly
  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final ch = event.character;
    if (ch != null && ch.isNotEmpty) {
      _terminal.textInput(ch);
      return KeyEventResult.handled;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter) {
      _terminal.keyInput(TerminalKey.enter);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _terminal.keyInput(TerminalKey.backspace);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      _terminal.keyInput(TerminalKey.tab);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _terminal.keyInput(TerminalKey.escape);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _terminal.keyInput(TerminalKey.arrowUp);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _terminal.keyInput(TerminalKey.arrowDown);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _terminal.keyInput(TerminalKey.arrowLeft);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _terminal.keyInput(TerminalKey.arrowRight);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  /// Build terminal body — разный для desktop и mobile
  Widget _buildTerminalBody() {
    final view = TerminalView(
      _terminal,
      theme: TerminalThemes.defaultTheme,
      autoResize: true,
      autofocus: true,
      // Desktop: hardware path. Mobile: IME (CustomTextEdit).
      hardwareKeyboardOnly: _isDesktop,
      // На Android часто помогает детект Backspace от IME
      deleteDetection: _isMobile,
    );

    // Desktop: явный Focus, чтобы ловить character, если xterm молчит
    if (_isDesktop) {
      return Focus(
        autofocus: true,
        onKeyEvent: (node, event) => _onKeyEvent(node, event),
        child: view,
      );
    }

    // Mobile: только TerminalView, без внешнего Focus/RawKeyboardListener
    return view;
  }

  /// Вставить из буфера обмена
  Future<void> _paste() async {
    final l10n = AppLocalizations.of(context);
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.isNotEmpty && _session != null) {
      _session!.stdin.add(Uint8List.fromList(utf8.encode(text)));
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.terminalPasteResult(text.isEmpty ? '(empty)' : text)),
          duration: const Duration(seconds: 2),
        ),
      );
    }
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
