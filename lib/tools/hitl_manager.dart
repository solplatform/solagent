import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import 'tool.dart';

/// Результат HITL-подтверждения
enum HitlResult {
  /// Пользователь подтвердил
  approved,

  /// Пользователь отклонил
  rejected,
}

/// Callback для headless HITL-подтверждения
typedef HitlConfirmCallback = Future<HitlResult> Function(
  Tool tool,
  Map<String, dynamic> parameters,
);

/// Менеджер HITL (Human-In-The-Loop) для подтверждения опасных команд.
///
/// Используется для опасных инструментов: write_file, systemctl_restart.
class HitlManager {
  /// Показать диалог подтверждения опасной команды.
  ///
  /// Возвращает [HitlResult.approved] если пользователь подтвердил,
  /// [HitlResult.rejected] если отклонил.
  static Future<HitlResult> confirm(
    BuildContext context,
    Tool tool,
    Map<String, dynamic> parameters,
  ) async {
    final l10n = AppLocalizations.of(context)!;

    final result = await showDialog<HitlResult>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _HitlConfirmDialog(
        tool: tool,
        parameters: parameters,
      ),
    );

    return result ?? HitlResult.rejected;
  }

  /// Headless версия подтверждения (для headless-скриптов).
  ///
  /// [callback] — колбэк для получения решения пользователя.
  /// Если callback не передан — автоматически одобряет.
  static Future<HitlResult> confirmHeadless(
    Tool tool,
    Map<String, dynamic> parameters, {
    HitlConfirmCallback? callback,
  }) async {
    if (callback != null) {
      return await callback(tool, parameters);
    }
    // По умолчанию — автоматически одобряем (для headless-тестов)
    return HitlResult.approved;
  }
}

/// Диалог подтверждения опасной команды
class _HitlConfirmDialog extends StatelessWidget {
  final Tool tool;
  final Map<String, dynamic> parameters;

  const _HitlConfirmDialog({
    required this.tool,
    required this.parameters,
  });

  /// Сформировать текстовое представление команды
  String _buildCommandPreview() {
    switch (tool.name) {
      case 'write_file':
        final path = parameters['path'] ?? '<path>';
        final content = parameters['content'] ?? '';
        return 'Записать файл:\n\nПуть: $path\nСодержимое: ${content.length > 200 ? "${content.substring(0, 200)}..." : content}';
      case 'systemctl_restart':
        final service = parameters['service'] ?? '<service>';
        return 'Перезапустить сервис:\n\n$service';
      default:
        return tool.description;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          const SizedBox(width: 8),
          Text(l10n.hitlConfirmTitle),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _buildCommandPreview(),
            style: const TextStyle(fontFamily: 'monospace'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(HitlResult.rejected),
          child: Text(l10n.hitlReject),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(HitlResult.approved),
          child: Text(l10n.hitlApprove),
        ),
      ],
    );
  }
}
