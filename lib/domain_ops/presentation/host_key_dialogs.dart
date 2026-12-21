import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

/// Диалог подтверждения неизвестного host key сервера.
Future<bool> showUnknownHostKeyDialog(
  BuildContext context,
  String fingerprintSha256,
) async {
  final l10n = AppLocalizations.of(context);
  return await showDialog<bool>(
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
}

/// Диалог подтверждения при изменении сохранённого host key.
Future<bool> showHostKeyMismatchDialog(
  BuildContext context,
  String savedFingerprint,
  String newFingerprint,
) async {
  final l10n = AppLocalizations.of(context);
  return await showDialog<bool>(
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
}
