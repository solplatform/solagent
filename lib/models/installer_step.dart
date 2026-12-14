/// Модель шага установки, извлечённого из RAG-чанков.

import 'package:uuid/uuid.dart';

class InstallerStep {
  final String id;
  final int step;
  final String title;
  final List<String> commands;
  final bool requiresRoot;
  final String? checkCommand;
  InstallerStepStatus status;

  InstallerStep({
    String? id,
    required this.step,
    required this.title,
    required this.commands,
    this.requiresRoot = false,
    this.checkCommand,
    this.status = InstallerStepStatus.pending,
  }) : id = id ?? const Uuid().v4();

  /// Парсинг из JSON-массива, возвращаемого LLM (без id/status).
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
      checkCommand: (json['checkCommand'] as String?)?.isEmpty == true
          ? null
          : json['checkCommand'] as String?,
    );
  }

  /// Парсинг списка шагов из JSON-массива (LLM response).
  static List<InstallerStep> fromJsonList(dynamic data) {
    if (data is List) {
      return data
          .whereType<Map<String, dynamic>>()
          .map((e) => InstallerStep.fromJson(e))
          .toList();
    }
    return [];
  }

  /// Сериализация в JSON для persistence.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'step': step,
      'title': title,
      'commands': commands,
      'requiresRoot': requiresRoot,
      'checkCommand': checkCommand ?? '',
      'status': status.name,
    };
  }

  /// Десериализация из persisted JSON.
  factory InstallerStep.fromJsonPersisted(Map<String, dynamic> json) {
    final statusRaw = json['status'] as String?;
    final status = _parseStatus(statusRaw);

    final checkCommandRaw = json['checkCommand'] as String?;

    return InstallerStep(
      id: json['id'] as String? ?? const Uuid().v4(),
      step: json['step'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      commands: (json['commands'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          [],
      requiresRoot: json['requiresRoot'] as bool? ?? false,
      checkCommand: checkCommandRaw?.isEmpty == true ? null : checkCommandRaw,
      status: status,
    );
  }

  static InstallerStepStatus _parseStatus(String? name) {
    switch (name) {
      case 'pending':
        return InstallerStepStatus.pending;
      case 'running':
        return InstallerStepStatus.running;
      case 'completed':
        return InstallerStepStatus.completed;
      case 'failed':
        return InstallerStepStatus.failed;
      case 'skipped':
        return InstallerStepStatus.skipped;
      case 'fixing':
        return InstallerStepStatus.fixing;
      case 'retried':
        return InstallerStepStatus.retried;
      default:
        return InstallerStepStatus.pending;
    }
  }

  @override
  String toString() =>
      'InstallerStep($step: $title, ${commands.length} commands, status=$status)';
}

/// Статус выполнения шага.
enum InstallerStepStatus {
  /// Ожидает выполнения
  pending,

  /// Выполняется
  running,

  /// Успешно завершён
  completed,

  /// Ошибка выполнения
  failed,

  /// Пропущен (checkCommand вернул 0)
  skipped,

  /// LLM анализирует ошибку и готовит исправление
  fixing,

  /// LLM исправила команду и выполнила успешно
  retried,
}
