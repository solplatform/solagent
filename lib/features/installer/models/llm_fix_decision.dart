/// Решение LLM по исправлению упавшей команды.
enum LlmFixAction {
  retry,
  skip,
  stop,
  unknown,
}

class LlmFixDecision {
  final LlmFixAction action;
  final String fixedCommand;
  final String reason;

  const LlmFixDecision({
    required this.action,
    required this.fixedCommand,
    required this.reason,
  });

  static LlmFixAction parseAction(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'retry':
        return LlmFixAction.retry;
      case 'skip':
        return LlmFixAction.skip;
      case 'stop':
        return LlmFixAction.stop;
      default:
        return LlmFixAction.unknown;
    }
  }
}
