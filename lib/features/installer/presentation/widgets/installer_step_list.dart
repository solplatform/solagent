import 'package:flutter/material.dart';

import '../../models/installer_step.dart';
import '../../models/installer_step_progress.dart';
import 'installer_step_card.dart';

/// Список шагов установки.
class InstallerStepList extends StatelessWidget {
  final List<InstallerStep> steps;
  final InstallerStepProgress Function(int step) progressFor;
  final bool enabled;
  final void Function(InstallerStep step) onExecute;
  final void Function(InstallerStep step) onUpdate;
  final void Function(InstallerStep step) onDelete;
  final void Function(InstallerStep step) onSkip;

  const InstallerStepList({
    super.key,
    required this.steps,
    required this.progressFor,
    required this.enabled,
    required this.onExecute,
    required this.onUpdate,
    required this.onDelete,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final step in steps)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InstallerStepCard(
              step: step,
              progress: progressFor(step.step),
              enabled: enabled,
              onExecute: () => onExecute(step),
              onUpdate: () => onUpdate(step),
              onDelete: () => onDelete(step),
              onSkip: () => onSkip(step),
            ),
          ),
      ],
    );
  }
}
