import 'package:uuid/uuid.dart';

import '../../../domain_ops/parsing/plan_parser.dart';

/// Шаг установки: номер, заголовок, pre-check команда и shell-команды.
///
/// Команды хранятся с исходными плейсхолдерами (`<domain>`, `<password>`...),
/// значения подставляются только в момент выполнения и не сохраняются.
class InstallerStep {
  final String id;
  final int step;
  final String title;
  final String? checkCommand;
  final List<String> commands;

  InstallerStep({
    String? id,
    required this.step,
    required this.title,
    this.checkCommand,
    List<String> commands = const [],
  })  : id = id ?? const Uuid().v4(),
        commands = List<String>.unmodifiable(commands);

  factory InstallerStep.fromParsed(ParsedPlanStep parsed) {
    return InstallerStep(
      step: parsed.step,
      title: parsed.title,
      checkCommand: parsed.checkCommand,
    );
  }

  InstallerStep copyWith({
    String? id,
    int? step,
    String? title,
    String? checkCommand,
    bool clearCheckCommand = false,
    List<String>? commands,
  }) {
    return InstallerStep(
      id: id ?? this.id,
      step: step ?? this.step,
      title: title ?? this.title,
      checkCommand:
          clearCheckCommand ? null : (checkCommand ?? this.checkCommand),
      commands: commands ?? this.commands,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'step': step,
        'title': title,
        'checkCommand': checkCommand ?? '',
        'commands': commands,
      };

  factory InstallerStep.fromJson(Map<String, dynamic> json) {
    final checkRaw = json['checkCommand'] as String?;
    return InstallerStep(
      id: json['id'] as String?,
      step: json['step'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      checkCommand: checkRaw == null || checkRaw.isEmpty ? null : checkRaw,
      commands: (json['commands'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          const [],
    );
  }

  @override
  String toString() =>
      'InstallerStep($step: $title, ${commands.length} commands)';
}
