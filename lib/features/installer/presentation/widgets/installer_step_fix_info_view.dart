import 'package:flutter/material.dart';

import '../../../../l10n/l10n.dart';

/// Лог LLM-исправления для шага (что предложила/решила LLM).
class InstallerStepFixInfoView extends StatelessWidget {
  final String fixInfo;

  const InstallerStepFixInfoView({super.key, required this.fixInfo});

  @override
  Widget build(BuildContext context) {
    if (fixInfo.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: theme.colorScheme.tertiary.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.lightbulb_outline,
                size: 14,
                color: theme.colorScheme.tertiary,
              ),
              const SizedBox(width: 4),
              Text(
                l10n.agentInstallLogLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.tertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SelectableText(
            fixInfo,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              height: 1.3,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
