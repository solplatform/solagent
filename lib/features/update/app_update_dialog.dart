import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/l10n.dart';
import '../../services/app_update_service.dart';

Future<void> openUpdateUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  try {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened) {
      await launchUrl(uri);
    }
  } catch (e) {
    debugPrint('[AppUpdate] failed to open $url: $e');
  }
}

/// Диалог «Доступно обновление» (как в SolSIP).
Future<void> showAppUpdateAvailableDialog(
  BuildContext context,
  AppUpdateResult result,
) async {
  final l10n = AppLocalizations.of(context);
  final action = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.system_update_alt),
          const SizedBox(width: 10),
          Expanded(child: Text(l10n.appUpdateAvailableTitle)),
        ],
      ),
      content: Text(
        l10n.appUpdateAvailableMessage(
          result.latestVersion ?? '',
          result.currentVersion ?? '',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop('skip'),
          child: Text(l10n.appUpdateSkip),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop('later'),
          child: Text(l10n.appUpdateLater),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop('update'),
          child: Text(l10n.appUpdateDownload),
        ),
      ],
    ),
  );
  if (action == 'skip' && result.latestVersion != null) {
    await AppUpdateService.instance.dismiss(result.latestVersion!);
  } else if (action == 'update') {
    await openUpdateUrl(result.releaseUrl ?? AppUpdateService.latestReleaseUrl);
  }
}
