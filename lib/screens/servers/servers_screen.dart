import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../l10n/l10n.dart';
import '../../data/server_profile_store.dart';
import '../../ssh/device_id_manager.dart';
import '../../ssh/host_key_store.dart';
import '../../ssh/key_generator.dart';
import '../../ssh/key_storage.dart';
import '../../ssh/ssh_bootstrap_result.dart';
import '../../ssh/ssh_bootstrap_service.dart';
import '../../ssh/ssh_client_service.dart';
import '../../ssh/ssh_errors.dart';
import '../../models/server_profile.dart';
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
  final _uuid = const Uuid();

  // Локальный список профилей (персистентность — через ServerProfileStore)
  final List<ServerProfile> _profiles = [];
  bool _isLoading = false;
  String? _loadError;

  // Состояние генерации ключа
  bool _isGenerating = false;

  // Состояние bootstrap
  bool _isBootstrapLoading = false;

  // Поля формы — сохраняются между повторными открытиями диалога
  final _labelCtrl = TextEditingController(text: 'Сервер 1');
  final _hostCtrl = TextEditingController();
  final _portCtrl = TextEditingController(text: '22');
  final _userCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  /// Загрузить профили из хранилища
  Future<void> _loadProfiles() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final profiles = await widget.profileStore.loadAll();
      if (mounted) {
        setState(() => _profiles.addAll(profiles));
      }
    } on ServerProfileStoreException catch (e) {
      if (mounted) {
        setState(() => _loadError = e.rawMessage);
        _showLoadErrorSnackBar(e);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadError = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Показать SnackBar с ошибкой загрузки
  void _showLoadErrorSnackBar(ServerProfileStoreException e) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final errorText = e.rawMessage ?? 'Unknown error';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.serversLoadError(errorText)),
        backgroundColor: Colors.orange.shade700,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  /// Сгенерировать SSH-ключ и показать диалог добавления сервера
  Future<void> _generateAndShowKey() async {
    setState(() => _isGenerating = true);

    try {
      // Получаем уникальный ID устройства
      final deviceId = await DeviceIdManager.getDeviceId();
      final comment = 'solagent@$deviceId';

      final key = SshKeyGenerator.generateEd25519(comment: comment);

      final id = _uuid.v4();
      await widget.keyStorage.savePrivateKey(id, key.privateKeyPem);

      if (mounted) {
        _showAddServerDialog(id, key);
      }
    } on SshKeyStorageException catch (e) {
      if (mounted) {
        _showStorageErrorDialog(e);
      }
    } catch (e) {
      if (mounted) {
        _showStorageErrorDialog(_sanitizeStorageError(e));
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  /// Диалог добавления сервера (после генерации ключа)
  void _showAddServerDialog(String keyId, GeneratedSshKey key) {
    final l10n = AppLocalizations.of(context);

    bool showKeyPreview = false;
    bool bootstrapEnabled = true;
    bool nopasswdEnabled = true;
    bool passwordVisible = false;

    showDialog(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(l10n.serversAddButton),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Поля сервера
                TextField(
                  controller: _labelCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.serversLabelField,
                    border: const OutlineInputBorder(),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _hostCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.serversHostField,
                    hintText: '192.168.1.1 или example.com',
                    border: const OutlineInputBorder(),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _portCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.serversPortField,
                    border: const OutlineInputBorder(),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _userCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.serversUsernameField,
                    border: const OutlineInputBorder(),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 16),

                // Поле пароля с глазиком
                TextField(
                  controller: _passwordCtrl,
                  obscureText: !passwordVisible,
                  decoration: InputDecoration(
                    labelText: l10n.bootstrapPasswordLabel,
                    hintText: l10n.bootstrapPasswordHint,
                    border: const OutlineInputBorder(),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    suffixIcon: IconButton(
                      icon: Icon(
                        passwordVisible
                            ? Icons.visibility
                            : Icons.visibility_off,
                        size: 20,
                      ),
                      onPressed: () => setDialogState(
                        () => passwordVisible = !passwordVisible,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Чекбокс bootstrap
                CheckboxListTile(
                  value: bootstrapEnabled,
                  onChanged: (v) => setDialogState(() => bootstrapEnabled = v ?? false),
                  title: Text(l10n.bootstrapInstallKeyCheckbox),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const SizedBox(height: 8),

                // Чекбокс NOPASSWD
                CheckboxListTile(
                  value: nopasswdEnabled,
                  onChanged: (v) => setDialogState(() => nopasswdEnabled = v ?? true),
                  title: Text(l10n.nopasswdCheckboxLabel),
                  subtitle: Text(l10n.nopasswdCheckboxSubtitle),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const SizedBox(height: 8),

                // Превью публичного ключа
                if (showKeyPreview) ...[
                  Text(
                    l10n.serversPublicKeyLabel,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    key.publicKeyAuthorizedKeys,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.serversAuthorizedKeysHint,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      FilledButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: key.publicKeyAuthorizedKeys),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(l10n.serversCopySuccess),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy, size: 16),
                        label: Text(l10n.serversCopyPublicKeyButton),
                      ),
                    ],
                  ),
                ],

                // Кнопка показать/скрыть ключ
                TextButton(
                  onPressed: () {
                    setDialogState(() => showKeyPreview = !showKeyPreview);
                  },
                  child: Text(
                    showKeyPreview
                        ? l10n.toggleKeyHidden
                        : l10n.toggleKeyVisible,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.cancel),
            ),
                FilledButton(
              onPressed: () async {
                // Валидация полей сервера
                final host = _hostCtrl.text.trim();
                final username = _userCtrl.text.trim();
                if (host.isEmpty || username.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(l10n.serversHostField),
                      backgroundColor: Colors.orange.shade700,
                    ),
                  );
                  return;
                }

                debugPrint('[ServersScreen] Creating profile: label=${_labelCtrl.text.trim()} host=$host port=${_portCtrl.text.trim()} user=$username keyId=$keyId');
                debugPrint('[ServersScreen] PublicKey: ${key.publicKeyAuthorizedKeys.substring(0, key.publicKeyAuthorizedKeys.length > 80 ? 80 : key.publicKeyAuthorizedKeys.length)}...');

                final newProfile = ServerProfile(
                  id: keyId,
                  label: _labelCtrl.text.trim().isEmpty
                      ? 'Сервер ${_profiles.length + 1}'
                      : _labelCtrl.text.trim(),
                  host: host,
                  port: int.tryParse(_portCtrl.text.trim()) ?? 22,
                  username: username,
                  keyId: keyId,
                  createdAt: DateTime.now(),
                  configureNopasswd: nopasswdEnabled,
                );

                Navigator.of(ctx).pop();

                if (bootstrapEnabled) {
                  // Bootstrap-путь: устанавливаем ключ на сервер по паролю
                  final deviceId = await DeviceIdManager.getDeviceId();
                  final bootstrapResult = await _bootstrapInstallKey(
                    profile: newProfile,
                    password: _passwordCtrl.text,
                    publicKey: key.publicKeyAuthorizedKeys,
                    keyId: keyId,
                    deviceId: deviceId,
                  );

                  if (bootstrapResult && mounted) {
                    // После успешного bootstrap — настраиваем NOPASSWD
                    await _setupNopasswdAfterBootstrap(
                      profile: newProfile,
                      password: _passwordCtrl.text,
                      enableNopasswd: nopasswdEnabled,
                    );
                  }
                } else {
                  // Ручной путь: сохраняем профиль, настраиваем NOPASSWD если есть пароль
                  await _saveProfile(newProfile);
                  if (nopasswdEnabled && _passwordCtrl.text.isNotEmpty) {
                    await _configureNopasswdWithPassword(
                      profile: newProfile,
                      password: _passwordCtrl.text,
                    );
                  } else if (nopasswdEnabled) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.nopasswdSetupError),
                          backgroundColor: Colors.orange.shade700,
                          duration: const Duration(seconds: 3),
                        ),
                      );
                    }
                  }
                }
              },
              child: Text(l10n.serversDone),
            ),
          ],
        ),
      ),
    );
  }

  /// Сохранить профиль в хранилище и обновить state
  Future<void> _saveProfile(ServerProfile profile) async {
    debugPrint('[ServersScreen] _saveProfile: label=${profile.label} host=${profile.host} port=${profile.port} keyId=${profile.keyId}');
    try {
      await widget.profileStore.save(profile);
      debugPrint('[ServersScreen] Profile saved to store');
      if (mounted) {
        setState(() => _profiles.add(profile));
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

  /// Bootstrap: генерируем ключ, устанавливаем на сервер по паролю, проверяем вход
  /// Возвращает true при успехе, false при ошибке
  Future<bool> _bootstrapInstallKey({
    required ServerProfile profile,
    required String password,
    required String publicKey,
    required String keyId,
    required String deviceId,
  }) async {
    final l10n = AppLocalizations.of(context);

    if (password.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.bootstrapPasswordRequired),
            backgroundColor: Colors.orange.shade700,
          ),
        );
      }
      return false;
    }

    setState(() => _isBootstrapLoading = true);

    try {
      final result = await SshBootstrapService().installKey(
        profile: profile,
        password: password,
        publicKeyAuthorizedKeys: publicKey,
        keyStorage: widget.keyStorage,
        newKeyId: keyId,
        deviceId: deviceId,
      );

      if (!mounted) return false;

      if (result.success) {
        // Успех — сохраняем профиль
        await widget.profileStore.save(profile);
        setState(() => _profiles.add(profile));
        // ignore: use_build_context_synchronously
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.bootstrapSuccess),
            backgroundColor: Colors.green.shade700,
            duration: const Duration(seconds: 3),
          ),
        );
        return true;
      } else {
        // Ошибка — показываем диалог, профиль НЕ сохраняем
        _showBootstrapErrorDialog(result);
        // Удаляем сгенерированный ключ чтобы не мусорить
        try {
          await widget.keyStorage.deletePrivateKey(keyId);
        } catch (_) {}
        return false;
      }
    } on SshKeyStorageException catch (e) {
      if (mounted) {
        _showStorageErrorDialog(e);
      }
      return false;
    } catch (e) {
      if (mounted) {
        _showStorageErrorDialog(_sanitizeStorageError(e));
      }
      return false;
    } finally {
      if (mounted) setState(() => _isBootstrapLoading = false);
    }
  }

  /// Показать диалог ошибки bootstrap
  void _showBootstrapErrorDialog(SshBootstrapResult result) {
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

    final errorMessage = result.errorMessage;

    showDialog(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.bootstrapFailedTitle,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (errorMessage != null) ...[
              SelectableText(
                errorMessage,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              l10n.bootstrapServerNoPasswordAuth,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.bootstrapRetryButton),
          ),
        ],
      ),
    );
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

  /// Показать диалог ошибки secure storage (libsecret)
  void _showStorageErrorDialog(SshKeyStorageException e) {
    final l10n = AppLocalizations.of(context);
    final errorMessage = e.rawMessage;

    showDialog(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.serversStorageError),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Для libsecret-ошибки показываем подсказку всегда —
            // сырой message уже отфильтрован и не нужен
            if (e.code == SshErrorCode.libsecretNotInstalled) ...[
              SelectableText(
                l10n.serversStorageErrorHint,
                style: const TextStyle(fontSize: 12),
              ),
            ] else if (e.code == SshErrorCode.external && errorMessage != null) ...[
              SelectableText(
                errorMessage,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
              const SizedBox(height: 12),
              SelectableText(
                l10n.serversStorageErrorHint,
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  /// Настроить NOPASSWD после успешного bootstrap (через парольный SSH-клиент)
  Future<void> _setupNopasswdAfterBootstrap({
    required ServerProfile profile,
    required String password,
    required bool enableNopasswd,
  }) async {
    if (!enableNopasswd || !mounted) return;

    final l10n = AppLocalizations.of(context);
    final sshService = SshClientService();

    try {
      // Подключаемся по паролю
      await sshService.connectWithPassword(
        profile,
        password,
        onUnknownHostKey: (_) async => true,
      );

      // Проверяем, root ли пользователь
      final whoamiResult = await sshService.runCommand('whoami');
      final isRoot = whoamiResult.stdout.trim() == 'root';

      if (!mounted) return;

      if (isRoot) {
        // Root — NOPASSWD не нужен
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.nopasswdSkippedRoot),
            backgroundColor: Colors.blue.shade700,
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        // Не root — настраиваем NOPASSWD
        final sudoUser = profile.username;
        final nopasswdCmd =
            'echo "$sudoUser ALL=(ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/solagent-nopasswd && sudo chmod 440 /etc/sudoers.d/solagent-nopasswd';
        final nopasswdResult = await sshService.runCommand(nopasswdCmd);

        if (!mounted) return;

        if (nopasswdResult.exitCode == 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.nopasswdSetupSuccess),
              backgroundColor: Colors.green.shade700,
              duration: const Duration(seconds: 3),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.nopasswdSetupError),
              backgroundColor: Colors.orange.shade700,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    } on Exception catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.nopasswdSetupError),
            backgroundColor: Colors.orange.shade700,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      await sshService.dispose();
    }
  }

  /// Настроить NOPASSWD через SSH с паролем (для ручного пути без bootstrap)
  Future<void> _configureNopasswdWithPassword({
    required ServerProfile profile,
    required String password,
  }) async {
    if (!mounted) return;

    final l10n = AppLocalizations.of(context);
    final sshService = SshClientService();

    try {
      await sshService.connectWithPassword(
        profile,
        password,
        onUnknownHostKey: (_) async => true,
      );

      final whoamiResult = await sshService.runCommand('whoami');
      final isRoot = whoamiResult.stdout.trim() == 'root';

      if (!mounted) return;

      if (isRoot) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.nopasswdSkippedRoot),
            backgroundColor: Colors.blue.shade700,
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        final sudoUser = profile.username;
        final nopasswdCmd =
            'echo "$sudoUser ALL=(ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/solagent-nopasswd && sudo chmod 440 /etc/sudoers.d/solagent-nopasswd';
        final nopasswdResult = await sshService.runCommand(nopasswdCmd);

        if (!mounted) return;

        if (nopasswdResult.exitCode == 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.nopasswdSetupSuccess),
              backgroundColor: Colors.green.shade700,
              duration: const Duration(seconds: 3),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.nopasswdSetupError),
              backgroundColor: Colors.orange.shade700,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    } on Exception catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.nopasswdSetupError),
            backgroundColor: Colors.orange.shade700,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      await sshService.dispose();
    }
  }

  /// Показать диалог подтверждения удаления
  Future<void> _showDeleteDialog(ServerProfile profile) async {
    final l10n = AppLocalizations.of(context);

    final confirmed = await showDialog<bool>(
          // ignore: use_build_context_synchronously
      context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.serversDeleteConfirmTitle),
            content: Text(
              l10n.deleteConfirmMessage(profile.label),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.serversDeleteCancelButton),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(l10n.serversDeleteConfirmButton),
              ),
            ],
          ),
        ) ??
        false;

    if (confirmed) {
      await _deleteProfile(profile);
    }
  }

  /// Показать диалог переустановки ключа на сервере
  Future<void> _showReinstallKeyDialog(ServerProfile profile) async {
    final l10n = AppLocalizations.of(context);
    bool passwordVisible = false;

    final result = await showDialog<bool>(
          // ignore: use_build_context_synchronously
      context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialogState) => AlertDialog(
              title: Text(l10n.reinstallKeyMenuItem),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.label,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _passwordCtrl,
                      obscureText: !passwordVisible,
                      decoration: InputDecoration(
                        labelText: l10n.bootstrapPasswordLabel,
                        hintText: l10n.bootstrapPasswordHint,
                        border: const OutlineInputBorder(),
                        filled: true,
                        fillColor: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        suffixIcon: IconButton(
                          icon: Icon(
                            passwordVisible
                                ? Icons.visibility
                                : Icons.visibility_off,
                            size: 20,
                          ),
                          onPressed: () => setDialogState(
                            () => passwordVisible = !passwordVisible,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: Text(l10n.serversDone),
                ),
              ],
            ),
          ),
        ) ??
        false;

    if (!result) return;

    final password = _passwordCtrl.text;
    if (password.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.bootstrapPasswordRequired),
            backgroundColor: Colors.orange.shade700,
          ),
        );
      }
      return;
    }

    setState(() => _isBootstrapLoading = true);

    try {
      // Получаем ID устройства
      final deviceId = await DeviceIdManager.getDeviceId();
      final comment = 'solagent@$deviceId';

      // Генерируем новый ключ
      final newKey = SshKeyGenerator.generateEd25519(comment: comment);
      final newKeyId = _uuid.v4();
      await widget.keyStorage.savePrivateKey(newKeyId, newKey.privateKeyPem);

      // Создаём временный профиль для bootstrap
      final tempProfile = ServerProfile(
        id: newKeyId,
        label: profile.label,
        host: profile.host,
        port: profile.port,
        username: profile.username,
        keyId: newKeyId,
        createdAt: DateTime.now(),
        configureNopasswd: profile.configureNopasswd,
      );

      // Вызываем bootstrap
      final result = await SshBootstrapService().installKey(
        profile: tempProfile,
        password: password,
        publicKeyAuthorizedKeys: newKey.publicKeyAuthorizedKeys,
        keyStorage: widget.keyStorage,
        newKeyId: newKeyId,
        deviceId: deviceId,
      );

      if (!mounted) return;

      if (result.success) {
        // Обновляем профиль с новым keyId
        final updatedProfile = profile.copyWith(keyId: newKeyId);
        await widget.profileStore.save(updatedProfile);
        if (!mounted) return;
        final index = _profiles.indexWhere((p) => p.id == profile.id);
        if (index != -1) {
          setState(() => _profiles[index] = updatedProfile);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.bootstrapSuccess),
            backgroundColor: Colors.green.shade700,
            duration: const Duration(seconds: 3),
          ),
        );
        // После переустановки ключа — настраиваем NOPASSWD
        if (profile.configureNopasswd) {
          await _setupNopasswdAfterBootstrap(
            profile: updatedProfile,
            password: password,
            enableNopasswd: true,
          );
        }
      } else {
        // Ошибка — показываем диалог, старый keyId не трогает
        _showBootstrapErrorDialog(result);
        // Удаляем сгенерированный ключ
        try {
          await widget.keyStorage.deletePrivateKey(newKeyId);
        } catch (_) {}
      }
    } on SshKeyStorageException catch (e) {
      if (mounted) {
        _showStorageErrorDialog(e);
      }
    } catch (e) {
      if (mounted) {
        _showStorageErrorDialog(_sanitizeStorageError(e));
      }
    } finally {
      if (mounted) setState(() => _isBootstrapLoading = false);
    }
  }

  /// Удалить профиль из хранилища и state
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

  /// Открыть чат с агентом для профиля
  void _openAgentChat(ServerProfile profile) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => AgentChatScreen(
          profile: profile,
          keyStorage: widget.keyStorage,
          hostKeyStore: widget.hostKeyStore,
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
