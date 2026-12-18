import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../../data/server_profile_store.dart';
import '../../ssh/device_id_manager.dart';
import '../../ssh/host_key_store.dart';
import '../../ssh/key_generator.dart';
import '../../ssh/key_storage.dart';
import '../../ssh/server_key_service.dart';
import '../../ssh/server_nopasswd_service.dart';
import '../../ssh/ssh_errors.dart';
import '../../ssh/ssh_session_password_cache.dart';
import '../../ssh/ssh_client_service.dart';
import '../../tools/agent_mode.dart';
import '../../models/server_profile.dart';
import 'add_server_dialog.dart';
import 'bootstrap_help_dialog.dart';
import 'server_terminal_screen.dart';
import '../chat/agent_chat_screen.dart';

/// Экран "Серверы" — управление SSH-профилями и генерация ключей
class ServersScreen extends StatefulWidget {
  final SshKeyStorage keyStorage;
  final HostKeyStore hostKeyStore;
  final ServerProfileStore profileStore;

  const ServersScreen({
    super.key,
    required this.keyStorage,
    required this.hostKeyStore,
    required this.profileStore,
  });

  @override
  State<ServersScreen> createState() => _ServersScreenState();
}

class _ServersScreenState extends State<ServersScreen> {
  late final ServerKeyService _keyService;
  late final ServerProfileStore _profileStore;

  final List<ServerProfile> _profiles = [];
  bool _isLoading = false;
  String? _loadError;
  bool _isGenerating = false;
  bool _isBootstrapLoading = false;

  @override
  void initState() {
    super.initState();
    _keyService = ServerKeyService(keyStorage: widget.keyStorage);
    _profileStore = widget.profileStore;
    _loadProfiles();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadProfiles() async {
    setState(() { _isLoading = true; _loadError = null; });
    try {
      final profiles = await _profileStore.loadAll();
      if (mounted) setState(() => _profiles.addAll(profiles));
      unawaited(_logProfilePublicKeys(profiles));
    } on ServerProfileStoreException catch (e) {
      if (mounted) {
        setState(() => _loadError = e.rawMessage);
        _showLoadErrorSnackBar(e);
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Залогировать публичные ключи существующих профилей (для диагностики и
  /// ручного добавления ключа в `authorized_keys` на сервере).
  Future<void> _logProfilePublicKeys(List<ServerProfile> profiles) async {
    try {
      final deviceId = await DeviceIdManager.getDeviceId();
      for (final p in profiles) {
        try {
          final pem = await widget.keyStorage.readPrivateKey(p.keyId);
          if (pem == null || pem.isEmpty) {
            debugPrint(
              '[ServersScreen] publicKey profile="${p.label}": no private key',
            );
            continue;
          }
          final pub = SshKeyGenerator.publicKeyAuthorizedKeysFromPem(
            pem,
            comment: 'solagent@$deviceId',
          );
          debugPrint(
            '[ServersScreen] publicKey profile="${p.label}" '
            'user=${p.username} host=${p.host} keyId=${p.keyId} pub=$pub',
          );
        } catch (e) {
          debugPrint(
            '[ServersScreen] publicKey profile="${p.label}" error: $e',
          );
        }
      }
    } catch (e) {
      debugPrint('[ServersScreen] publicKey logging failed: $e');
    }
  }

  void _showLoadErrorSnackBar(ServerProfileStoreException e) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.serversLoadError(e.rawMessage ?? 'Unknown error')),
        backgroundColor: Colors.orange.shade700,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  /// Сгенерировать SSH-ключ и показать диалог добавления сервера
  Future<void> _generateAndShowKey() async {
    setState(() => _isGenerating = true);
    try {
      final result = await _keyService.generateAndSaveKey();
      if (!mounted) return;

      final dialogResult = await showDialog<AddServerResult>(
        context: context,
        builder: (ctx) => AddServerDialog(
          keyStorage: widget.keyStorage,
          keyId: result.keyId,
          sshKey: result.sshKey,
          existingProfileCount: _profiles.length,
        ),
      );

      if (!mounted || dialogResult == null) return;
      await _handleAddServerResult(dialogResult);
    } on SshKeyStorageException catch (e) {
      if (mounted) _showStorageErrorDialog(e);
    } catch (e) {
      if (mounted) _showStorageErrorDialog(_sanitizeStorageError(e));
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  /// Обработать результат добавления сервера
  Future<void> _handleAddServerResult(AddServerResult result) async {
    debugPrint('[ServersScreen] _handleAddServerResult START profile=${result.profile.label} installKey=${result.installKey} nopasswd=${result.configureNopasswd}');
    if (!mounted) return;

    // Сохраняем профиль
    try {
      debugPrint('[ServersScreen] Saving profile to store...');
      await _profileStore.save(result.profile);
      debugPrint('[ServersScreen] Profile saved, adding to list');
      setState(() => _profiles.add(result.profile));
    } on ServerProfileStoreException catch (e) {
      if (mounted) {
        _showStorageErrorDialog(
          SshKeyStorageException(code: SshErrorCode.external, rawMessage: e.rawMessage),
        );
      }
      return;
    }

    // Bootstrap
    debugPrint('[ServersScreen] installKey=${result.installKey}');
    if (result.installKey) {
      debugPrint('[ServersScreen] Starting bootstrap...');
      final bootstrapResult = await _keyService.installKeyOnServer(
        profile: result.profile,
        password: result.password ?? '',
        publicKey: result.sshKey.publicKeyAuthorizedKeys,
        keyId: result.keyId,
      );
      debugPrint('[ServersScreen] Bootstrap done: success=${bootstrapResult.success}');

      if (!mounted) return;
      if (!bootstrapResult.success) {
        _showBootstrapError(
          bootstrapResult,
          onRetry: () => _retryInstallKeyForAdd(result),
        );
        return;
      }
    }

    // NOPASSWD
    if (result.configureNopasswd && !result.installKey && (result.password ?? '').isNotEmpty) {
      await _configureNopasswdWithPassword(
        profile: result.profile,
        password: result.password!,
      );
    } else if (result.configureNopasswd &&
        result.installKey &&
        (result.password ?? '').isNotEmpty) {
      final nopasswdResult = await ServerNopasswdService(
        sshService: SshClientService(),
      ).configure(profile: result.profile, password: result.password ?? '');

      if (!mounted) return;
      _showNopasswdResult(nopasswdResult);
    }

    if (mounted && result.installKey) {
      SshSessionAddServerDraft.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).bootstrapSuccess),
          backgroundColor: Colors.green.shade700,
        ),
      );
    }
  }

  /// Повторная попытка установки ключа для сценария «Добавить сервер»
  /// (пароль берётся из in-memory кэша сеанса).
  Future<void> _retryInstallKeyForAdd(AddServerResult result) async {
    if (!mounted) return;
    final password = SshSessionPasswordCache.get(
          host: result.profile.host,
          port: result.profile.port,
          username: result.profile.username,
        ) ??
        '';
    final bootstrapResult = await _keyService.installKeyOnServer(
      profile: result.profile,
      password: password,
      publicKey: result.sshKey.publicKeyAuthorizedKeys,
      keyId: result.keyId,
    );
    if (!mounted) return;
    if (!bootstrapResult.success) {
      _showBootstrapError(
        bootstrapResult,
        onRetry: () => _retryInstallKeyForAdd(result),
      );
      return;
    }
    if (result.configureNopasswd && password.isNotEmpty) {
      final nopasswdResult = await ServerNopasswdService(
        sshService: SshClientService(),
      ).configure(profile: result.profile, password: password);
      if (!mounted) return;
      _showNopasswdResult(nopasswdResult);
    }
    if (mounted) {
      SshSessionAddServerDraft.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).bootstrapSuccess),
          backgroundColor: Colors.green.shade700,
        ),
      );
    }
  }

  /// Показать ошибку bootstrap.
  ///
  /// [onRetry] — если задан, кнопка «Повторить» закрывает диалог и запускает
  /// повторную попытку.
  void _showBootstrapError(
    BootstrapResult result, {
    Future<void> Function()? onRetry,
  }) {
    debugPrint('[ServersScreen] _showBootstrapError START errorCode=${result.errorCode}');
    try {
      final l10n = AppLocalizations.of(context);
      late String title;
      switch (result.errorCode) {
        case SshErrorCode.bootstrapAuthFailed:
          title = l10n.bootstrapAuthFailedMessage;
          break;
        case SshErrorCode.bootstrapVerifyFailed:
          title = l10n.bootstrapVerifyFailedMessage;
          break;
        case SshErrorCode.bootstrapFailed:
          title = l10n.bootstrapFailedTitle;
          break;
        case SshErrorCode.passwordRequired:
          title = l10n.bootstrapPasswordRequired;
          break;
        case SshErrorCode.bootstrapServerNoPasswordAuth:
          title = l10n.bootstrapServerNoPasswordAuth;
          break;
        default:
          title = l10n.bootstrapFailedTitle;
      }
      debugPrint('[ServersScreen] Showing dialog with title=$title');
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              Expanded(child: Text(title)),
              IconButton(
                tooltip: l10n.bootstrapHelpTooltip,
                icon: const Icon(Icons.info_outline),
                onPressed: () => showBootstrapHelpDialog(context),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.bootstrapFailedTitle, style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (result.errorMessage != null) ...[
                  SelectableText(result.errorMessage!, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                ],
                if (result.errorCode == SshErrorCode.bootstrapAuthFailed) ...[
                  const SizedBox(height: 8),
                  Text(l10n.bootstrapAuthFailedHint, style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                ],
                const SizedBox(height: 12),
                Text(l10n.bootstrapServerNoPasswordAuth, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.cancel)),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                if (onRetry != null) {
                  onRetry();
                }
              },
              child: Text(l10n.bootstrapRetryButton),
            ),
          ],
        ),
      );
      debugPrint('[ServersScreen] _showBootstrapError DIALOG SHOWED OK');
    } catch (e, st) {
      debugPrint('[ServersScreen] _showBootstrapError ERROR: $e\n$st');
    }
  }

  /// Показать ошибку secure storage
  void _showStorageErrorDialog(SshKeyStorageException e) {
    final l10n = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.serversStorageError),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (e.code == SshErrorCode.libsecretNotInstalled) ...[
              SelectableText(l10n.serversStorageErrorHint, style: const TextStyle(fontSize: 12)),
            ] else if (e.code == SshErrorCode.external && e.rawMessage != null) ...[
              SelectableText(e.rawMessage!, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              const SizedBox(height: 12),
              SelectableText(l10n.serversStorageErrorHint, style: const TextStyle(fontSize: 12)),
            ],
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
      ),
    );
  }

  SshKeyStorageException _sanitizeStorageError(Object e) {
    final es = e.toString().toLowerCase();
    if (es.contains('libsecret') || es.contains('keyring') || es.contains('kwallet') ||
        es.contains('all authentication methods failed')) {
      return const SshKeyStorageException(code: SshErrorCode.libsecretNotInstalled);
    }
    return SshKeyStorageException(code: SshErrorCode.external, rawMessage: e.toString());
  }

  void _showNopasswdResult(NopasswdResult r) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final c = r.success ? Colors.green.shade700 : Colors.orange.shade700;
    final t = r.isRoot ? l10n.nopasswdSkippedRoot : r.success ? l10n.nopasswdSetupSuccess : l10n.nopasswdSetupError;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), backgroundColor: c, duration: const Duration(seconds: 3)));
  }

  Future<void> _configureNopasswdWithPassword({required ServerProfile profile, required String password}) async {
    if (!mounted) return;
    final sshService = SshClientService();
    try {
      final r = await ServerNopasswdService(sshService: sshService).configure(profile: profile, password: password);
      if (mounted) _showNopasswdResult(r);
    } catch (e) {
      try { await sshService.dispose(); } catch (_) {}
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).nopasswdSetupError), backgroundColor: Colors.orange.shade700));
      }
    }
  }

  /// Показать публичный ключ существующего профиля (для ручного добавления
  /// на сервер в `~/.ssh/authorized_keys`).
  Future<void> _showPublicKeyDialog(ServerProfile profile) async {
    if (!mounted) return;
    try {
      final pem = await widget.keyStorage.readPrivateKey(profile.keyId);
      if (pem == null || pem.isEmpty) {
        if (mounted) {
          final l10n = AppLocalizations.of(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.errorKeyNotFound)),
          );
        }
        return;
      }
      final deviceId = await DeviceIdManager.getDeviceId();
      final publicKey = SshKeyGenerator.publicKeyAuthorizedKeysFromPem(
        pem,
        comment: 'solagent@$deviceId',
      );
      debugPrint(
        '[ServersScreen] publicKey profile="${profile.label}" '
        'user=${profile.username} host=${profile.host} '
        'keyId=${profile.keyId} pub=$publicKey',
      );
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Публичный ключ'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${profile.username}@${profile.host}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  publicKey,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Добавьте эту строку в ~/.ssh/authorized_keys на сервере '
                  '(если нет пароля для bootstrap).',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: publicKey));
                Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.serversCopySuccess)),
                  );
                }
              },
              child: Text(l10n.copy),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.serversDone),
            ),
          ],
        ),
      );
    } catch (e) {
      debugPrint('[ServersScreen] publicKey error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  Future<void> _showReinstallKeyDialog(ServerProfile profile) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final cachedPassword = SshSessionPasswordCache.get(
      host: profile.host,
      port: profile.port,
      username: profile.username,
    );
    final passwordCtrl = TextEditingController(text: cachedPassword ?? '');
    String? password = cachedPassword;
    bool pwVisible = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDs) => AlertDialog(
          title: Text(l10n.reinstallKeyMenuItem),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(profile.label, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              TextField(
                controller: passwordCtrl,
                obscureText: !pwVisible,
                decoration: InputDecoration(
                  labelText: l10n.bootstrapPasswordLabel, hintText: l10n.bootstrapPasswordHint,
                  border: const OutlineInputBorder(), filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.bootstrapHelpTooltip,
                        icon: const Icon(Icons.info_outline, size: 20),
                        onPressed: () => showBootstrapHelpDialog(context),
                      ),
                      IconButton(
                        icon: Icon(pwVisible ? Icons.visibility : Icons.visibility_off, size: 20),
                        onPressed: () => setDs(() => pwVisible = !pwVisible),
                      ),
                    ],
                  ),
                ),
                onChanged: (v) => password = v,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.cancel)),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.serversDone)),
          ],
        ),
      ),
    ) ?? false;
    passwordCtrl.dispose();

    if (!confirmed || password == null) return;
    await _runReinstall(profile, password!);
  }

  /// Выполнить переустановку ключа (с возможностью повтора из диалога ошибки).
  Future<void> _runReinstall(ServerProfile profile, String password) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _isBootstrapLoading = true);
    try {
      ServerProfile? updatedProfile;
      final result = await _keyService.reinstallKey(
        profile: profile,
        password: password,
        onUpdateProfile: (updated) {
          updatedProfile = updated;
          if (!mounted) return;
          _profileStore.save(updated).then((_) {
            if (!mounted) return;
            final idx = _profiles.indexWhere((p) => p.id == profile.id);
            if (idx != -1) setState(() => _profiles[idx] = updated);
          });
        },
        onDeleteOldKey: (oldId) => widget.keyStorage.deletePrivateKey(oldId).catchError((_) {}),
      );
      if (!mounted) return;
      if (result.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.bootstrapSuccess), backgroundColor: Colors.green.shade700));
        if (profile.configureNopasswd && password.isNotEmpty) {
          await _configureNopasswdWithPassword(
            profile: updatedProfile ?? profile,
            password: password,
          );
        }
      } else {
        _showBootstrapError(result, onRetry: () => _runReinstall(profile, password));
      }
    } on SshKeyStorageException catch (e) {
      if (mounted) _showStorageErrorDialog(e);
    } catch (e) {
      if (mounted) _showStorageErrorDialog(_sanitizeStorageError(e));
    } finally {
      if (mounted) setState(() => _isBootstrapLoading = false);
    }
  }

  Future<void> _showDeleteDialog(ServerProfile profile) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.serversDeleteConfirmTitle),
            content: Text(l10n.deleteConfirmMessage(profile.label)),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.serversDeleteCancelButton)),
              FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.serversDeleteConfirmButton)),
            ],
          ),
        ) ?? false;
    if (confirmed) await _deleteProfile(profile);
  }

  Future<void> _deleteProfile(ServerProfile profile) async {

    try {
      await widget.profileStore.delete(profile.id);
      if (mounted) {
        setState(() => _profiles.remove(profile));
      }
    } on ServerProfileStoreException catch (e) {
      if (mounted) {
        _showStorageErrorDialog(
          SshKeyStorageException(
            code: SshErrorCode.external,
            rawMessage: e.rawMessage,
          ),
        );
      }
    }
  }

  /// Открыть терминал для профиля
  void _openTerminal(ServerProfile profile) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => ServerTerminalScreen(
          profile: profile,
          keyStorage: widget.keyStorage,
          hostKeyStore: widget.hostKeyStore,
        ),
      ),
    );
  }

  /// Открыть чат с агентом для профиля в заданном режиме.
  void _openAgentChat(ServerProfile profile, {AgentMode mode = AgentMode.consultant}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => AgentChatScreen(
          profile: profile,
          keyStorage: widget.keyStorage,
          hostKeyStore: widget.hostKeyStore,
          initialMode: mode,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.serversTitle),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null && _profiles.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 64,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n.serversLoadError(_loadError!),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _loadProfiles,
                        icon: const Icon(Icons.refresh),
                        label: Text(l10n.retry),
                      ),
                    ],
                  ),
                )
              : _profiles.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.dns,
                            size: 64,
                            color: theme.colorScheme.outlineVariant,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            l10n.serversEmpty,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.serversEmptyHint,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _profiles.length,
                      itemBuilder: (ctx, index) {
                        final profile = _profiles[index];
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.dns),
                            title: Text(profile.label),
                            subtitle: Text(
                              '${profile.host}:${profile.port} (${profile.username})',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_vert),
                                  onSelected: (value) {
                                    switch (value) {
                                      case 'terminal':
                                        _openTerminal(profile);
                                        break;
                                      case 'agent':
                                        _openAgentChat(profile);
                                        break;
                                      case 'research':
                                        _openAgentChat(profile, mode: AgentMode.research);
                                        break;
                                      case 'diagnostics':
                                        _openAgentChat(profile, mode: AgentMode.diagnostics);
                                        break;
                                      case 'pubkey':
                                        _showPublicKeyDialog(profile);
                                        break;
                                      case 'reinstall':
                                        _showReinstallKeyDialog(profile);
                                        break;
                                      case 'delete':
                                        _showDeleteDialog(profile);
                                        break;
                                    }
                                  },
                                  itemBuilder: (ctx) => [
                                    PopupMenuItem(
                                      value: 'terminal',
                                      child: Row(
                                        children: [
                                          const Icon(Icons.terminal, size: 20),
                                          const SizedBox(width: 12),
                                          Text(l10n.serversNavTitle),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'agent',
                                      child: Row(
                                        children: [
                                          const Icon(Icons.chat, size: 20),
                                          const SizedBox(width: 12),
                                          Text(l10n.agentChatTooltip),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'research',
                                      child: Row(
                                        children: [
                                          Icon(Icons.travel_explore, size: 20),
                                          SizedBox(width: 12),
                                          Text('Исследование среды'),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'diagnostics',
                                      child: Row(
                                        children: [
                                          Icon(Icons.medical_services_outlined, size: 20),
                                          SizedBox(width: 12),
                                          Text('Диагностика сервера'),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'pubkey',
                                      child: const Row(
                                        children: [
                                          Icon(Icons.vpn_key_outlined, size: 20),
                                          SizedBox(width: 12),
                                          Text('Публичный ключ'),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'reinstall',
                                      child: Row(
                                        children: [
                                          const Icon(Icons.refresh, size: 20),
                                          const SizedBox(width: 12),
                                          Text(l10n.reinstallKeyMenuItem),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuDivider(),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Row(
                                        children: [
                                          const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                                          const SizedBox(width: 12),
                                          Text(
                                            l10n.serversDeleteConfirmButton,
                                            style: const TextStyle(color: Colors.red),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: (_isGenerating || _isBootstrapLoading) ? null : _generateAndShowKey,
        icon: _isGenerating || _isBootstrapLoading
            ? SizedBox(
                width: 20,
                height: 20,
                child: const CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.key),
        label: Text(l10n.serversAddButton),
      ),
    );
  }
}
