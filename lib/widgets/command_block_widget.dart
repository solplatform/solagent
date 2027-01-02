import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Карточка с командой из markdown-блока.
///
/// Отображает язык, текст команды и кнопку Copy.
class CommandBlockWidget extends StatefulWidget {
  /// Язык блока (bash, shell, sh и т.д.).
  final String language;

  /// Текст команды.
  final String command;

  const CommandBlockWidget({
    super.key,
    required this.language,
    required this.command,
  });

  @override
  State<CommandBlockWidget> createState() => _CommandBlockWidgetState();
}

class _CommandBlockWidgetState extends State<CommandBlockWidget> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.command));
    if (mounted) {
      setState(() => _copied = true);
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _copied = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final langLabel = _langLabel(widget.language);

    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Header: language badge + copy button
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
          ),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                langLabel,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onPrimaryContainer,
                  fontFamily: 'monospace',
                ),
              ),
            ),
            const Spacer(),
            IconButton(
              icon: Icon(
                _copied ? Icons.check_rounded : Icons.copy_rounded,
                size: 14,
                color: _copied
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              tooltip: _copied ? 'Copied' : 'Copy',
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(),
              onPressed: _copy,
            ),
          ]),
        ),
        // Command text
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
          child: SelectableText(
            widget.command,
            style: TextStyle(
              fontSize: 12,
              fontFamily: 'monospace',
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
      ]),
    );
  }

  String _langLabel(String lang) {
    switch (lang.toLowerCase()) {
      case 'bash':
      case 'sh':
      case 'shell':
      case 'zsh':
        return 'SHELL';
      case 'python':
        return 'PYTHON';
      case 'yaml':
      case 'yml':
        return 'YAML';
      case 'json':
        return 'JSON';
      case 'dockerfile':
        return 'DOCKER';
      default:
        return lang.toUpperCase();
    }
  }
}
