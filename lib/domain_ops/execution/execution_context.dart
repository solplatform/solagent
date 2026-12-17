import 'command_preparer.dart';

/// Единый контекст выполнения команд шага: привилегии + подготовка команд.
///
/// Применяется одинаково к precheck, install-командам, LLM-исправлениям
/// и verify, чтобы проверка и установка шли в одном privilege-контексте.
class ExecutionContext {
  final bool isRoot;
  final CommandPreparer preparer;

  const ExecutionContext({
    required this.isRoot,
    this.preparer = const CommandPreparer(),
  });

  /// Подготовить команду к выполнению (добавить sudo, если нужно).
  String prepare(String command) =>
      preparer.withSudoIfNeeded(command, isRoot: isRoot);
}
