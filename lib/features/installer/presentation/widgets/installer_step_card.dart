import 'package:flutter/material.dart';

import '../../../../l10n/l10n.dart';
import '../../models/installer_step.dart';
import '../../models/installer_step_progress.dart';
import '../../models/installer_step_status.dart';
import 'installer_step_commands_view.dart';
import 'installer_step_error_view.dart';
import 'installer_step_fix_info_view.dart';
import 'installer_step_output_view.dart';
import 'installer_step_status_view.dart';

/// Карточка одного шага установки: статус, действия, команды, вывод, ошибка.
class InstallerStepCard extends StatelessWidget {
  final InstallerStep step;
  final InstallerStepProgress progress;
  final bool enabled;
  final VoidCallback onExecute;
  final VoidCallback onUpdate;
  final VoidCallback onDelete;
  final VoidCallback onSkip;

  const InstallerStepCard({
    super.key,
    required this.step,
    required this.progress,
    required this.enabled,
    required this.onExecute,
    required this.onUpdate,
    required this.onDelete,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final status = progress.status;
    final info = installerStepStatusInfo(status, theme, l10n);
    final showExecute = status == InstallerStepStatus.pending;
    final showFailedActions = status == InstallerStepStatus.failed;
    final showRerun = status == InstallerStepStatus.completed ||
        status == InstallerStepStatus.retried ||
        status == InstallerStepStatus.skipped;

    final Color? cardColor;
    switch (status) {
      case InstallerStepStatus.running:
      case InstallerStepStatus.fixing:
        cardColor = theme.colorScheme.primaryContainer.withValues(alpha: 0.3);
        break;
      case InstallerStepStatus.failed:
        cardColor = theme.colorScheme.errorContainer;
        break;
      case InstallerStepStatus.completed:
      case InstallerStepStatus.retried:
        cardColor = theme.colorScheme.surfaceContainerHighest;
        break;
      case InstallerStepStatus.skipped:
        cardColor = theme.colorScheme.tertiaryContainer.withValues(alpha: 0.15);
        break;
      case InstallerStepStatus.pending:
        cardColor = null;
        break;
    }

    return Card(
      elevation: info.isBusy ? 4 : 1,
      color: cardColor,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InstallerStepStatusAvatar(info: info),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${step.step}. ${step.title}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          decoration:
                              info.isDone ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(info.icon, size: 10, color: info.color),
                          const SizedBox(width: 4),
                          Text(
                            info.text,
                            style: TextStyle(
                              fontSize: 11,
                              color: info.color,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (showExecute && enabled)
                  FilledButton.tonalIcon(
                    onPressed: onExecute,
                    icon: const Icon(Icons.play_arrow, size: 16),
                    label: Text(l10n.agentInstallExecuteStep),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 32),
                    ),
                  ),
                if (showRerun)
                  TextButton.icon(
                    onPressed: enabled ? onUpdate : null,
                    icon: const Icon(Icons.system_update_alt, size: 16),
                    label: Text(l10n.agentInstallUpdate),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 32),
                    ),
                  ),
                if (showFailedActions)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: enabled ? onExecute : null,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: Text(l10n.agentInstallRetry),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 32),
                        ),
                      ),
                      const SizedBox(width: 4),
                      TextButton.icon(
                        onPressed: enabled ? onSkip : null,
                        icon: const Icon(Icons.skip_next, size: 16),
                        label: Text(l10n.agentInstallSkip),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 32),
                        ),
                      ),
                    ],
                  ),
                if (enabled && !status.isBusy)
                  IconButton(
                    tooltip: l10n.agentInstallDelete,
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline, size: 18),
                    color: theme.colorScheme.error,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                  ),
              ],
            ),
            InstallerStepCommandsView(commands: step.commands),
            InstallerStepOutputView(output: progress.outputLog),
            if (progress.llmFixInfo != null && progress.llmFixInfo!.isNotEmpty)
              InstallerStepFixInfoView(fixInfo: progress.llmFixInfo!),
            if (progress.error != null && progress.error!.isNotEmpty)
              InstallerStepErrorView(error: progress.error!),
          ],
        ),
      ),
    );
  }
}
