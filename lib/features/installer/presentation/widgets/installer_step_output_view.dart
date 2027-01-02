import 'package:flutter/material.dart';

import '../../../../l10n/l10n.dart';

/// Сворачиваемый вывод команд шага (monospace, до 20 строк в свёрнутом виде).
class InstallerStepOutputView extends StatefulWidget {
  final String output;

  const InstallerStepOutputView({super.key, required this.output});

  @override
  State<InstallerStepOutputView> createState() =>
      _InstallerStepOutputViewState();
}

class _InstallerStepOutputViewState extends State<InstallerStepOutputView> {
  bool _collapsed = true;
  static const _maxLines = 20;

  @override
  Widget build(BuildContext context) {
    if (widget.output.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final lines = widget.output.split('\n');
    final displayLines =
        _collapsed ? lines.take(_maxLines).toList() : lines;
    final isTruncated = lines.length > _maxLines;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              Icons.code,
              size: 14,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              l10n.agentInstallOutputLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          width: double.infinity,
          constraints: BoxConstraints(
            maxHeight: _collapsed ? 200 : double.infinity,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: SelectableText(
                  displayLines.join('\n'),
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    height: 1.3,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (isTruncated) ...[
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () => setState(() => _collapsed = !_collapsed),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _collapsed ? Icons.expand_more : Icons.expand_less,
                  size: 14,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 2),
                Text(
                  _collapsed
                      ? l10n.agentInstallShowAll
                      : l10n.agentInstallCollapse,
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  l10n.installerOutputLines(lines.length),
                  style: TextStyle(
                    fontSize: 10,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
