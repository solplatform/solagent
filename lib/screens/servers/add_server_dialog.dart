import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../../ssh/key_generator.dart';
import '../../ssh/key_storage.dart';
import '../../ssh/ssh_command_parser.dart';
import '../../ssh/ssh_session_password_cache.dart';
import '../../models/server_profile.dart';
import 'bootstrap_help_dialog.dart';

/// Результат заполнения диалога добавления сервера
class AddServerResult {
  final ServerProfile profile;
  final GeneratedSshKey sshKey;
  final String keyId;
  final String? password;
  final bool installKey;
  final bool configureNopasswd;

  /// Пути к ключам из `ssh -i ...` пользовательской команды подключения
  /// (используются как локальные ключи при bootstrap).
  final List<String> identityFiles;

  const AddServerResult({
    required this.profile,
    required this.sshKey,
    required this.keyId,
    this.password,
    required this.installKey,
    required this.configureNopasswd,
    this.identityFiles = const [],
  });
}

/// Диалог добавления нового SSH-сервера.
class AddServerDialog extends StatefulWidget {
  final SshKeyStorage keyStorage;
  final String keyId;
  final GeneratedSshKey sshKey;
  final int existingProfileCount;

  const AddServerDialog({
    super.key,
    required this.keyStorage,
    required this.keyId,
    required this.sshKey,
    required this.existingProfileCount,
  });

  @override
  State<AddServerDialog> createState() => _AddServerDialogState();
}

class _AddServerDialogState extends State<AddServerDialog> {
  final _labelCtrl = TextEditingController(text: 'Сервер 1');
  final _hostCtrl = TextEditingController();
  final _portCtrl = TextEditingController(text: '22');
  final _userCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _commandCtrl = TextEditingController();

  final List<String> _identityFiles = [];
  String? _commandError;
  List<String> _commandWarnings = const [];

  bool _showKeyPreview = false;
  bool _bootstrapEnabled = true;
  bool _nopasswdEnabled = true;
  bool _passwordVisible = false;

  /// На Android/iOS нет локальных `~/.ssh/id_*` — подсказка про них не нужна.
  bool get _isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  void initState() {
    super.initState();
    if (SshSessionAddServerDraft.label != null) {
      _labelCtrl.text = SshSessionAddServerDraft.label!;
    }
    if (SshSessionAddServerDraft.host != null) {
      _hostCtrl.text = SshSessionAddServerDraft.host!;
    }
    if (SshSessionAddServerDraft.port != null) {
      _portCtrl.text = SshSessionAddServerDraft.port!;
    }
    if (SshSessionAddServerDraft.username != null) {
      _userCtrl.text = SshSessionAddServerDraft.username!;
    }
    if (SshSessionAddServerDraft.password != null) {
      _passwordCtrl.text = SshSessionAddServerDraft.password!;
    }
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _passwordCtrl.dispose();
    _commandCtrl.dispose();
    super.dispose();
  }

  /// Разобрать пользовательскую SSH-команду и заполнить поля подключения.
  ///
  /// Поддерживает формат облачных консолей: `ssh -l serj 153.51.189.196`,
  /// а также `-p`, `-i`, `user@host`, `ssh://user@host:port`.
  void _applySshCommand(String value) {
    final l10n = AppLocalizations.of(context);
    final text = value.trim();
    if (text.isEmpty) {
      setState(() {
        _commandError = null;
        _commandWarnings = const [];
        _identityFiles.clear();
      });
      return;
    }

    try {
      final target = SshCommandParser.parse(text);
      setState(() {
        _hostCtrl.text = target.host;
        _portCtrl.text = target.port.toString();
        final user = target.username;
        if (user != null && user.isNotEmpty) {
          _userCtrl.text = user;
        }
        _identityFiles
          ..clear()
          ..addAll(target.identityFiles);
        _commandError = null;
        _commandWarnings = target.ignoredOptions;
      });
    } on SshCommandParseException catch (e) {
      setState(() {
        _commandError = _commandErrorText(l10n, e.error);
        _commandWarnings = const [];
        _identityFiles.clear();
      });
    }
  }

  Future<void> _pasteSshCommand() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (!mounted || text.trim().isEmpty) return;
    _commandCtrl.text = text.trim();
    _applySshCommand(text);
  }

  String _commandErrorText(AppLocalizations l10n, SshCommandError error) {
    switch (error) {
      case SshCommandError.empty:
      case SshCommandError.notSsh:
        return l10n.serversSshCommandNotSsh;
      case SshCommandError.noHost:
        return l10n.serversSshCommandNoHost;
      case SshCommandError.invalidPort:
        return l10n.serversSshCommandBadPort;
      case SshCommandError.invalidCommand:
        return l10n.serversSshCommandParseError;
    }
  }

  void _submit() {
    final l10n = AppLocalizations.of(context);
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

    final label = _labelCtrl.text.trim().isEmpty
        ? 'Сервер ${widget.existingProfileCount + 1}'
        : _labelCtrl.text.trim();
    SshSessionAddServerDraft.save(
      label: label,
      host: host,
      port: _portCtrl.text.trim(),
      username: username,
      password: _passwordCtrl.text,
    );

    final result = AddServerResult(
      profile: ServerProfile(
        id: widget.keyId,
        label: label,
        host: host,
        port: int.tryParse(_portCtrl.text.trim()) ?? 22,
        username: username,
        keyId: widget.keyId,
        createdAt: DateTime.now(),
        configureNopasswd: _nopasswdEnabled,
      ),
      sshKey: widget.sshKey,
      keyId: widget.keyId,
      password: _passwordCtrl.text,
      installKey: _bootstrapEnabled,
      configureNopasswd: _nopasswdEnabled,
      identityFiles: List<String>.unmodifiable(_identityFiles),
    );

    Navigator.of(context).pop<AddServerResult>(result);
  }

  Widget _textField({
    required TextEditingController controller,
    required String? labelText,
    String? hintText,
    TextInputType? keyboardType,
    Widget? suffixIcon,
    bool obscure = false,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: labelText,
        hintText: hintText,
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        suffixIcon: suffixIcon,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final key = widget.sshKey;

    return AlertDialog(
      title: Text(l10n.serversAddButton),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _textField(
              controller: _commandCtrl,
              labelText: l10n.serversSshCommandField,
              hintText: l10n.serversSshCommandHint,
              onChanged: _applySshCommand,
              suffixIcon: IconButton(
                tooltip: l10n.serversSshCommandPasteTooltip,
                icon: const Icon(Icons.content_paste, size: 20),
                onPressed: _pasteSshCommand,
              ),
            ),
            if (_commandError != null) ...[
              const SizedBox(height: 6),
              Text(
                _commandError!,
                style: TextStyle(color: Colors.red.shade700, fontSize: 12),
              ),
            ],
            if (_commandWarnings.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                l10n.serversSshCommandIgnoredOptions(_commandWarnings.join('; ')),
                style: TextStyle(color: Colors.orange.shade800, fontSize: 12),
              ),
            ],
            const SizedBox(height: 12),
            _textField(controller: _labelCtrl, labelText: l10n.serversLabelField),
            const SizedBox(height: 12),
            _textField(controller: _hostCtrl, labelText: l10n.serversHostField, hintText: '192.168.1.1'),
            const SizedBox(height: 12),
            _textField(controller: _portCtrl, labelText: l10n.serversPortField, keyboardType: TextInputType.number),
            const SizedBox(height: 12),
            _textField(controller: _userCtrl, labelText: l10n.serversUsernameField),
            const SizedBox(height: 16),
            _textField(
              controller: _passwordCtrl, labelText: l10n.bootstrapPasswordLabel,
              hintText: _isMobile ? l10n.bootstrapPasswordHintMobile : l10n.bootstrapPasswordHint, obscure: !_passwordVisible,
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: l10n.bootstrapHelpTooltip,
                    icon: const Icon(Icons.info_outline, size: 20),
                    onPressed: () => showBootstrapHelpDialog(context),
                  ),
                  IconButton(
                    icon: Icon(_passwordVisible ? Icons.visibility : Icons.visibility_off, size: 20),
                    onPressed: () => setState(() => _passwordVisible = !_passwordVisible),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _bootstrapEnabled,
              onChanged: (v) => setState(() => _bootstrapEnabled = v ?? false),
              title: Text(l10n.bootstrapInstallKeyCheckbox),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _nopasswdEnabled,
              onChanged: (v) => setState(() => _nopasswdEnabled = v ?? true),
              title: Text(l10n.nopasswdCheckboxLabel),
              subtitle: Text(l10n.nopasswdCheckboxSubtitle),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            const SizedBox(height: 8),
            if (_showKeyPreview) ...[
              Text(l10n.serversPublicKeyLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              SelectableText(key.publicKeyAuthorizedKeys, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
              const SizedBox(height: 8),
              Text(l10n.serversAuthorizedKeysHint, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: key.publicKeyAuthorizedKeys));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.serversCopySuccess), duration: const Duration(seconds: 2)),
                  );
                },
                icon: const Icon(Icons.copy, size: 16),
                label: Text(l10n.serversCopyPublicKeyButton),
              ),
            ],
            TextButton(
              onPressed: () => setState(() => _showKeyPreview = !_showKeyPreview),
              child: Text(_showKeyPreview ? l10n.toggleKeyHidden : l10n.toggleKeyVisible),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop<AddServerResult>(null), child: Text(l10n.cancel)),
        FilledButton(onPressed: _submit, child: Text(l10n.serversDone)),
      ],
    );
  }
}