import 'package:flutter/material.dart';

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

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.request.initialValue ?? '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    return AlertDialog(
      title: Text('Параметр <${request.name}>'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(request.prompt),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('OK'),
        ),
      ],
    );
  }
}
