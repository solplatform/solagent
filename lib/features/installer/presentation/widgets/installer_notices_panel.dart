import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../domain_ops/presentation/linkified_text.dart';
import '../../../../l10n/l10n.dart';
import '../../models/installer_notice.dart';

/// Панель сообщений установщика: about, ход шагов, LLM-fix, финальная справка.
class InstallerNoticesPanel extends StatelessWidget {
  final List<InstallerNotice> notices;

  const InstallerNoticesPanel({super.key, required this.notices});

  Future<void> _copyNotice(
    BuildContext context,
    AppLocalizations l10n,
    String text,
  ) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(l10n.copied_to_clipboard),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (notices.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return ExpansionTile(
      initiallyExpanded: true,
      tilePadding: EdgeInsets.zero,
      title: Text(
        l10n.installerNoticesTitle(notices.length),
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      children: [
        for (final notice in notices)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _background(notice.kind, theme),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color:
                      _foreground(notice.kind, theme).withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _icon(notice.kind),
                    size: 16,
                    color: _foreground(notice.kind, theme),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LinkifiedText(
                      notice.message,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: l10n.copy,
                    onPressed: () => _copyNotice(
                      context,
                      l10n,
                      notice.message,
                    ),
                    icon: const Icon(Icons.copy, size: 15),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  IconData _icon(InstallerNoticeKind kind) {
    switch (kind) {
      case InstallerNoticeKind.info:
        return Icons.info_outline;
      case InstallerNoticeKind.success:
        return Icons.check_circle_outline;
      case InstallerNoticeKind.warning:
        return Icons.warning_amber_rounded;
      case InstallerNoticeKind.error:
        return Icons.error_outline;
      case InstallerNoticeKind.fix:
        return Icons.lightbulb_outline;
    }
  }

  Color _foreground(InstallerNoticeKind kind, ThemeData theme) {
    switch (kind) {
      case InstallerNoticeKind.info:
        return theme.colorScheme.primary;
      case InstallerNoticeKind.success:
        return Colors.green;
      case InstallerNoticeKind.warning:
        return Colors.orange;
      case InstallerNoticeKind.error:
        return theme.colorScheme.error;
      case InstallerNoticeKind.fix:
        return theme.colorScheme.tertiary;
    }
  }

  Color _background(InstallerNoticeKind kind, ThemeData theme) {
    switch (kind) {
      case InstallerNoticeKind.info:
        return theme.colorScheme.primaryContainer.withValues(alpha: 0.25);
      case InstallerNoticeKind.success:
        return Colors.green.withValues(alpha: 0.08);
      case InstallerNoticeKind.warning:
        return Colors.orange.withValues(alpha: 0.10);
      case InstallerNoticeKind.error:
        return theme.colorScheme.errorContainer.withValues(alpha: 0.35);
      case InstallerNoticeKind.fix:
        return theme.colorScheme.tertiaryContainer.withValues(alpha: 0.3);
    }
  }
}
