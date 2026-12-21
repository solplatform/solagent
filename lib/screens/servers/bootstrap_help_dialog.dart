import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

/// Локализованный диалог-справка: почему bootstrap-установка ключа может не
/// проходить (заблокированный пароль, keyboard-interactive/PAM, локальные
/// ключи ~/.ssh, ручной путь на Android/iOS).
Future<void> showBootstrapHelpDialog(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.info_outline),
          const SizedBox(width: 8),
          Expanded(child: Text(l10n.bootstrapHelpTitle)),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: SelectableText(
            l10n.bootstrapHelpBody,
            style: const TextStyle(fontSize: 13, height: 1.35),
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(l10n.bootstrapHelpClose),
        ),
      ],
    ),
  );
}
