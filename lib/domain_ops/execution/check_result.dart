import '../models/command_result.dart';

/// Результат проверки состояния (checkCommand).
///
/// Важно различать «цель не достигнута» и «проверку невозможно выполнить»:
/// во втором случае нельзя запускать установку и нельзя звать LLM.
enum CheckOutcome {
  /// Цель достигнута (checkCommand exit 0).
  achieved,

  /// Проверка выполнена и показала, что цель не достигнута.
  notAchieved,

  /// Проверку невозможно выполнить: права, отсутствие команды, sudo-пароль,
  /// сбой SSH/runner'а и т.п.
  checkError,
}

/// Результат проверки состояния с трёхзначным исходом.
class CheckResult {
  final CheckOutcome outcome;
  final int exitCode;
  final String command;
  final String output;
  final String? error;

  const CheckResult({
    required this.outcome,
    required this.command,
    this.exitCode = 0,
    this.output = '',
    this.error,
  });

  bool get isAchieved => outcome == CheckOutcome.achieved;
  bool get isNotAchieved => outcome == CheckOutcome.notAchieved;
  bool get isCheckError => outcome == CheckOutcome.checkError;

  /// Человекочитаемое описание для логов и ошибки шага.
  String describe() {
    final details = output.isNotEmpty ? output : (error ?? '');
    if (details.isEmpty) {
      return 'exitCode=$exitCode, команда: $command';
    }
    return '$details (exitCode=$exitCode, команда: $command)';
  }

  /// Оценить результат выполнения checkCommand.
  factory CheckResult.evaluate(
    CommandResult result, {
    required String command,
  }) {
    final output = '${result.stdout}${result.stderr}'.trim();
    if (result.exitCode == 0) {
      return CheckResult(
        outcome: CheckOutcome.achieved,
        command: command,
        exitCode: result.exitCode,
        output: output,
      );
    }
    if (_isCheckError(result.exitCode, output)) {
      return CheckResult(
        outcome: CheckOutcome.checkError,
        command: command,
        exitCode: result.exitCode,
        output: output,
        error: 'проверка невыполнима (права/окружение)',
      );
    }
    return CheckResult(
      outcome: CheckOutcome.notAchieved,
      command: command,
      exitCode: result.exitCode,
      output: output,
    );
  }

  /// Проверка не смогла выполниться из-за исключения runner'а/SSH.
  factory CheckResult.fromException(
    Object exception, {
    required String command,
  }) {
    return CheckResult(
      outcome: CheckOutcome.checkError,
      command: command,
      exitCode: -1,
      output: exception.toString(),
      error: 'ошибка выполнения проверки',
    );
  }

  static final List<RegExp> _infraErrorPatterns = [
    RegExp(r'permission denied', caseSensitive: false),
    RegExp(r'operation not permitted', caseSensitive: false),
    RegExp(r'command not found', caseSensitive: false),
    RegExp(
      r'sudo:.*(?:a password is required|a terminal is required|'
      r'no tty present|not allowed|may not run)',
      caseSensitive: false,
    ),
    RegExp(r'cannot connect to the docker daemon', caseSensitive: false),
    RegExp(r'error during connect', caseSensitive: false),
    RegExp(r'is the docker daemon running', caseSensitive: false),
    RegExp(r'could not resolve host', caseSensitive: false),
  ];

  static bool _isCheckError(int exitCode, String output) {
    if (exitCode < 0) return true;
    // 126 — cannot execute, 127 — command not found.
    if (exitCode == 126 || exitCode == 127) return true;
    if (output.isEmpty) return false;
    for (final pattern in _infraErrorPatterns) {
      if (pattern.hasMatch(output)) return true;
    }
    return false;
  }
}
