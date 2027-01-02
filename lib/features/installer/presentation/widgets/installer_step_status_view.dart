import 'package:flutter/material.dart';

import '../../../../l10n/l10n.dart';
import '../../models/installer_step_status.dart';

/// Визуальное представление статуса шага (иконка, цвет, подпись).
class InstallerStepStatusInfo {
  final Color color;
  final IconData icon;
  final String text;
  final bool isDone;
  final bool isBusy;

  const InstallerStepStatusInfo({
    required this.color,
    required this.icon,
    required this.text,
    required this.isDone,
    required this.isBusy,
  });
}

InstallerStepStatusInfo installerStepStatusInfo(
  InstallerStepStatus status,
  ThemeData theme,
  AppLocalizations l10n,
) {
  switch (status) {
    case InstallerStepStatus.pending:
      return InstallerStepStatusInfo(
        color: theme.colorScheme.onSurfaceVariant,
        icon: Icons.circle_outlined,
        text: l10n.installerStepPending,
        isDone: false,
        isBusy: false,
      );
    case InstallerStepStatus.running:
      return InstallerStepStatusInfo(
        color: theme.colorScheme.primary,
        icon: Icons.sync,
        text: l10n.installerStepRunning,
        isDone: false,
        isBusy: true,
      );
    case InstallerStepStatus.completed:
      return InstallerStepStatusInfo(
        color: Colors.green,
        icon: Icons.check,
        text: l10n.agentInstallStatusCompleted,
        isDone: true,
        isBusy: false,
      );
    case InstallerStepStatus.failed:
      return InstallerStepStatusInfo(
        color: Colors.red,
        icon: Icons.error,
        text: l10n.agentInstallStatusFailed,
        isDone: false,
        isBusy: false,
      );
    case InstallerStepStatus.skipped:
      return InstallerStepStatusInfo(
        color: Colors.amber,
        icon: Icons.skip_next,
        text: l10n.agentInstallStatusSkipped,
        isDone: true,
        isBusy: false,
      );
    case InstallerStepStatus.fixing:
      return InstallerStepStatusInfo(
        color: Colors.orange,
        icon: Icons.autorenew,
        text: l10n.agentInstallStatusFixing,
        isDone: false,
        isBusy: true,
      );
    case InstallerStepStatus.retried:
      return InstallerStepStatusInfo(
        color: Colors.green,
        icon: Icons.refresh_rounded,
        text: l10n.agentInstallStatusRetried,
        isDone: true,
        isBusy: false,
      );
  }
}

/// Круглый индикатор статуса шага (спиннер для активных статусов).
class InstallerStepStatusAvatar extends StatelessWidget {
  final InstallerStepStatusInfo info;

  const InstallerStepStatusAvatar({super.key, required this.info});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 12,
      backgroundColor: info.color,
      child: info.isBusy
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Icon(info.icon, size: 14, color: Colors.white),
    );
  }
}
