import 'package:flutter/material.dart';

import '../../../../l10n/l10n.dart';
import '../../models/installer_plan.dart';
import '../../models/installer_step_progress.dart';
import '../../models/installer_step_status.dart';

/// Заголовок экрана установки: домен, прогресс-бар и счётчик шагов.
class InstallerProgressHeader extends StatelessWidget {
  final InstallerPlan plan;
  final InstallerStepProgress Function(int step) progressFor;

  const InstallerProgressHeader({
    super.key,
    required this.plan,
    required this.progressFor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final total = plan.steps.length;
    final done = plan.steps
        .where((s) => progressFor(s.step).status.isDone)
        .length;
    final ratio = total == 0 ? 0.0 : done / total;

    return Card(
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.install_desktop,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${l10n.agentInstallTitle}: ${plan.domain.name}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        plan.domain.value,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '$done / $total',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(value: ratio, minHeight: 4),
          ],
        ),
      ),
    );
  }
}
