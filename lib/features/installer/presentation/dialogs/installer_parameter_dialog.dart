import 'package:flutter/material.dart';

import '../../../../l10n/l10n.dart';
import '../../models/installer_parameter.dart';

/// Показать диалог ввода значения параметра установки (`<domain>`, пароли...).
Future<String?> showInstallerParameterDialog(
  BuildContext context,
  InstallerParameterRequest request,
) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _InstallerParameterDialog(request: request),
  );
}

class _InstallerParameterDialog extends StatefulWidget {
  final InstallerParameterRequest request;

  const _InstallerParameterDialog({required this.request});

  @override
  State<_InstallerParameterDialog> createState() =>
      _InstallerParameterDialogState();
}

class _InstallerParameterDialogState
    extends State<_InstallerParameterDialog> {
  late final TextEditingController _controller;
  late bool _obscure;
  String? _errorText;
  String? _selectedChoice;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.request.initialValue ?? '',
    );
    _obscure = widget.request.isPassword;
    final choices = widget.request.choices;
    if (choices != null && choices.isNotEmpty) {
      _selectedChoice = choices.contains(widget.request.initialValue)
          ? widget.request.initialValue
          : choices.first;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final request = widget.request;
    final choices = request.choices;
    if (choices != null && choices.isNotEmpty) {
      Navigator.of(context).pop(_selectedChoice ?? choices.first);
      return;
    }
    final value = _controller.text.trim();
    if (value.isEmpty) {
      final l10n = AppLocalizations.of(context);
      setState(() => _errorText = l10n.installerParamEmptyValue);
      return;
    }
    if (InstallerParameterCatalog.isAddressParameter(request.name) &&
        !InstallerParameterCatalog.isValidAddress(request.name, value)) {
      final l10n = AppLocalizations.of(context);
      setState(() => _errorText = request.name == 'public-ip'
          ? l10n.installerParamPublicIpInvalid
          : l10n.installerParamPrivateIpInvalid);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final request = widget.request;
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(InstallerParameterCatalog.titleFor(request.name, l10n)),
          const SizedBox(height: 2),
          Text(
            l10n.installerParamLabel(request.name),
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(InstallerParameterCatalog.promptFor(request.name, l10n)),
          const SizedBox(height: 12),
          if (request.choices != null && request.choices!.isNotEmpty)
            ...request.choices!.map((choice) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    _selectedChoice == choice
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                  ),
                  title: Text(
                    InstallerParameterCatalog.choiceLabel(
                      request.name,
                      choice,
                      l10n,
                    ),
                  ),
                  onTap: () => setState(() => _selectedChoice = choice),
                ))
          else
            TextField(
              controller: _controller,
              autofocus: true,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                errorText: _errorText,
                suffixIcon: request.isPassword
                    ? IconButton(
                        icon: Icon(
                          _obscure ? Icons.visibility : Icons.visibility_off,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      )
                    : null,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(l10n.installerParamDialogCancel),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('OK'),
        ),
      ],
    );
  }
}
