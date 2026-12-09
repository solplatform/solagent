/// Событие агентного цикла — используется для передачи промежуточных
/// шагов (tool call, результат, HITL, финальный ответ) в UI.
///
/// Sealed class: расширение перечня не ломает existing code.
sealed class AgentEvent {
  const AgentEvent();
}

/// LLM решил вызвать инструмент.
class ToolCallEvent extends AgentEvent {
  final String toolName;
  final Map<String, dynamic> arguments;

  const ToolCallEvent({
    required this.toolName,
    required this.arguments,
  });
}

/// Инструмент выполнен — результат stdout/stderr/exitCode.
class ToolResultEvent extends AgentEvent {
  final String toolName;
  final String stdout;
  final String stderr;
  final int? exitCode;
  final bool success;

  const ToolResultEvent({
    required this.toolName,
    required this.stdout,
    this.stderr = '',
    required this.exitCode,
    required this.success,
  });
}

/// Требуется подтверждение пользователя (HITL) для опасного инструмента.
class HitlRequestEvent extends AgentEvent {
  final String toolName;
  final Map<String, dynamic> arguments;

  const HitlRequestEvent({
    required this.toolName,
    required this.arguments,
  });
}

/// Финальный ответ LLM — цикл завершён.
class FinalAnswerEvent extends AgentEvent {
  final String text;

  const FinalAnswerEvent({required this.text});
}

/// Ошибка на каком-то этапе цикла.
class ErrorEvent extends AgentEvent {
  final String message;

  const ErrorEvent({required this.message});
}
