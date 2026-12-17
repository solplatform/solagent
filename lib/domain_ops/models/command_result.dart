/// Результат выполнения shell-команды на сервере.
///
/// Не зависит от SSH-библиотеки, чтобы доменные операции можно было
/// тестировать с фейковым runner'ом.
class CommandResult {
  final String stdout;
  final String stderr;
  final int exitCode;

  const CommandResult({
    required this.stdout,
    required this.stderr,
    required this.exitCode,
  });

  bool get success => exitCode == 0;
}
