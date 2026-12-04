import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ssh/ssh_client_service.dart';
import '../features/settings/settings_provider.dart';
import 'tool.dart';
import 'tool_executor.dart';
import 'hitl_manager.dart';

/// Сообщение от агента
class AgentMessage {
  final String text;
  final bool isToolCall;
  final Tool? tool;
  final Map<String, dynamic>? toolParameters;
  final ToolResult? toolResult;
  final bool isAssistant;

  const AgentMessage({
    required this.text,
    this.isToolCall = false,
    this.tool,
    this.toolParameters,
    this.toolResult,
    this.isAssistant = true,
  });
}

/// Провайдер агента (Фаза 4 — агент на фронте).
///
/// Агент на фронте выбирает tools на основе вопроса (function-calling).
/// HITL на опасных действиях.
/// Без LangGraph (Вариант C).
class AgentNotifier extends StateNotifier<List<AgentMessage>> {
  final SshClientService _sshService;
  final SettingsNotifier _settingsNotifier;

  AgentNotifier(this._sshService, this._settingsNotifier)
      : super([]);

  /// Добавить сообщение
  void _addMessage(AgentMessage message) {
    state = [...state, message];
  }

  /// Выполнить инструмент с HITL
  Future<ToolResult?> _executeWithHitl(
    BuildContext context,
    Tool tool,
    Map<String, dynamic> parameters,
  ) async {
    // Безопасные инструменты — выполняем сразу
    if (!tool.isDangerous) {
      debugPrint('Executing safe tool: ${tool.name}');
      final executor = ToolExecutor(_sshService);
      return await executor.execute(tool, parameters);
    }

    // Опасные инструменты — HITL
    debugPrint('Dangerous tool: ${tool.name} — showing HITL dialog');
    final result = await HitlManager.confirm(context, tool, parameters);

    if (result == HitlResult.rejected) {
      debugPrint('Tool rejected by user: ${tool.name}');
      return null;
    }

    debugPrint('Tool approved by user: ${tool.name}');
    final executor = ToolExecutor(_sshService);
    return await executor.execute(tool, parameters);
  }

  /// Обработать вопрос пользователя
  ///
  /// В текущей реализации — прямой вызов LLM (function-calling будет в следующей итерации).
  Future<void> processQuestion(String question) async {
    // Добавляем сообщение пользователя
    _addMessage(
      AgentMessage(
        text: question,
        isAssistant: false,
      ),
    );

    // TODO: В следующей итерации — LLM function-calling для выбора tools
    // Пока — прямой вызов LLM (fallback)
    _addMessage(
      AgentMessage(
        text: 'Processing...',
        isAssistant: true,
      ),
    );
  }
}

/// Провайдер агента
final agentProvider =
    StateNotifierProvider<AgentNotifier, List<AgentMessage>>((ref) {
  final sshService = ref.watch(sshClientServiceProvider);
  final settingsNotifier = ref.watch(settingsProvider.notifier);

  return AgentNotifier(sshService, settingsNotifier);
});

/// Провайдер SSH-клиента (заглушка для тестирования)
final sshClientServiceProvider = Provider<SshClientService>((ref) {
  return SshClientService();
});
