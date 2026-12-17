import 'package:flutter/material.dart';

/// Ошибка выполнения шага (показывается в карточке шага).
class InstallerStepErrorView extends StatelessWidget {
  final String error;

  const InstallerStepErrorView({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    if (error.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: SelectableText(
        error,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 11,
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
    );
  }
}
