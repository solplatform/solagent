import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../../ssh/key_generator.dart';
import '../../ssh/key_storage.dart';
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

  const AddServerResult({
    required this.profile,
    required this.sshKey,
    required this.keyId,
    this.password,
    required this.installKey,
    required this.configureNopasswd,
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

  bool _showKeyPreview = false;
  bool _bootstrapEnabled = true;
  bool _nopasswdEnabled = true;
  bool _passwordVisible = false;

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
    super.dispose();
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
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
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
              hintText: l10n.bootstrapPasswordHint, obscure: !_passwordVisible,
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