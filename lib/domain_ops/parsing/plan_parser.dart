/// Один шаг, извлечённый из `00-plan.md`.
class ParsedPlanStep {
  final int step;
  final String title;
  final String? checkCommand;

  const ParsedPlanStep({
    required this.step,
    required this.title,
    this.checkCommand,
  });
}

/// Детерминированный парсер плана установки из `00-plan.md`.
///
/// Формат строки плана:
/// `1. Сервер: Docker, Go | `command -v docker``
class PlanParser {
  static final _withCheck = RegExp(
    r'^\s*(\d+)\.\s+(.+?)\s*\|\s*`([^`]+)`\s*$',
    multiLine: true,
  );
  static final _withoutCheck = RegExp(
    r'^\s*(\d+)\.\s+(.+?)\s*$',
    multiLine: true,
  );

  List<ParsedPlanStep> parse(String planText) {
    final steps = <ParsedPlanStep>[];
    final seen = <int>{};

    for (final m in _withCheck.allMatches(planText)) {
      final step = int.tryParse(m.group(1)!);
      if (step == null || !seen.add(step)) continue;
      final title = m.group(2)!.trim();
      final check = m.group(3)!.trim();
      steps.add(ParsedPlanStep(
        step: step,
        title: title,
        checkCommand: check.isEmpty ? null : check,
      ));
    }

    if (steps.isEmpty) {
      for (final m in _withoutCheck.allMatches(planText)) {
        final step = int.tryParse(m.group(1)!);
        if (step == null || !seen.add(step)) continue;
        final title = m.group(2)!.trim();
        if (title.isEmpty) continue;
        steps.add(ParsedPlanStep(step: step, title: title));
      }
    }

    steps.sort((a, b) => a.step.compareTo(b.step));
    return steps;
  }
}
