/// Модель шага установки, извлечённого из RAG-чанков.

class InstallerStep {
  final int step;
  final String title;
  final List<String> commands;
  final bool requiresRoot;

  const InstallerStep({
    required this.step,
    required this.title,
    required this.commands,
    this.requiresRoot = false,
  });

  /// Парсинг из JSON-массива, возвращаемого LLM.
  factory InstallerStep.fromJson(Map<String, dynamic> json) {
    final commandsRaw = json['commands'];
    final List<String> commands = [];
    if (commandsRaw is List) {
      commands.addAll(commandsRaw.whereType<String>());
    } else if (commandsRaw is String) {
      commands.add(commandsRaw);
    }

    return InstallerStep(
      step: json['step'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      commands: commands,
      requiresRoot: json['requiresRoot'] as bool? ?? false,
    );
  }

  /// Парсинг списка шагов из JSON-массива.
  static List<InstallerStep> fromJsonList(dynamic data) {
    if (data is List) {
      return data
          .whereType<Map<String, dynamic>>()
          .map((e) => InstallerStep.fromJson(e))
          .toList();
    }
    return [];
  }

  @override
  String toString() => 'InstallerStep($step: $title, ${commands.length} commands)';
}

/// Статус выполнения шага.
enum InstallerStepStatus {
  pending,
  running,
  completed,
  failed,
  skipped,
}
