import '../ssh/ssh_client_service.dart';
import '../ssh/ssh_errors.dart';
import 'tool.dart';
import 'trajectory_logger.dart';

/// Результат выполнения инструмента
class ToolResult {
  final Tool tool;
  final bool success;
  final String output;
  final String? error;
  final String command;
  final int? exitCode;
  final Duration duration;

  const ToolResult({
    required this.tool,
    required this.success,
    required this.output,
    this.error,
    required this.command,
    required this.exitCode,
    required this.duration,
  });

  @override
  String toString() =>
      'ToolResult(tool=${tool.name}, success=$success, exitCode=$exitCode, duration=${duration.inMilliseconds}ms)';
}

/// Сервис для выполнения tools на сервере через SSH.
///
/// Tools выполняются на сервере пользователя через SSH-соединение из Flutter.
/// Не на бэкенде.
class ToolExecutor {
  final SshClientService _sshService;
  final TrajectoryLogger? logger;

  ToolExecutor(this._sshService, {this.logger});

  /// Выполнить инструмент на сервере
  Future<ToolResult> execute(
    Tool tool,
    Map<String, dynamic> parameters,
  ) async {
    final command = _buildCommand(tool, parameters);
    final stopwatch = Stopwatch()..start();

    try {
      final result = await _sshService.runCommand(command);
      stopwatch.stop();
      final duration = stopwatch.elapsed;

      final toolResult = ToolResult(
        tool: tool,
        success: result.exitCode == 0,
        output: result.stdout,
        error: result.exitCode == 0 ? null : result.stderr,
        command: command,
        exitCode: result.exitCode,
        duration: duration,
      );

      await logger?.log(
        tool: tool.name,
        args: parameters,
        command: command,
        result: result,
        duration: duration,
      );

      return toolResult;
    } on SshConnectionException catch (e) {
      stopwatch.stop();
      return ToolResult(
        tool: tool,
        success: false,
        output: '',
        error: e.rawMessage,
        command: command,
        exitCode: null,
        duration: stopwatch.elapsed,
      );
    } catch (e) {
      stopwatch.stop();
      return ToolResult(
        tool: tool,
        success: false,
        output: '',
        error: e.toString(),
        command: command,
        exitCode: null,
        duration: stopwatch.elapsed,
      );
    }
  }

  /// Сформировать команду для выполнения инструмента
  String _buildCommand(Tool tool, Map<String, dynamic> parameters) {
    switch (tool.name) {
      case 'read_file':
        final path = parameters['path'] as String;
        return 'cat "$path" 2>&1';

      case 'write_file':
        final path = parameters['path'] as String;
        final content = parameters['content'] as String;
        // Используем heredoc для безопасной записи
        return '''cat > "$path" << 'SOLEOF'
$content
SOLEOF''';

      case 'systemctl_status':
        final service = parameters['service'] as String;
        return 'systemctl status "$service" 2>&1';

      case 'systemctl_restart':
        final service = parameters['service'] as String;
        return 'systemctl restart "$service" 2>&1';

      case 'get_logs':
        final service = parameters['service'] as String;
        return 'journalctl -u "$service" -n 50 --no-pager 2>&1';

      case 'check_ports':
        return 'ss -tlnp 2>&1';

      case 'validate_config':
        return 'flexisip -t 2>&1';

      case 'log_action':
        final action = parameters['action'] as String;
        final command = parameters['command'] as String;
        final summary = parameters['summary'] as String;
        final sessionId = parameters['session_id'] as String? ?? '';
        final ts = DateTime.now().toUtc().toIso8601String();
        final jsonLine = '{"timestamp":"$ts","action":"$action","command":"$command","summary":"$summary","session_id":"$sessionId"}';
        return "mkdir -p \$HOME/.solagent && echo '$jsonLine' >> \$HOME/.solagent/actions.log && echo 'Logged: $action'";

      case 'read_actions_log':
        final query = parameters['query'] as String?;
        final offset = (parameters['offset'] as int? ?? 0).toInt();
        final limit = (parameters['limit'] as int? ?? 50).toInt();

        if (query != null && query.isNotEmpty) {
          // Поиск по тексту: grep -> пропустить offset -> вернуть limit
          final escapedQuery = query.replaceAll("'", r"'\''");
          return "grep -i '$escapedQuery' ~/.solagent/actions.log 2>/dev/null | tail -n +\$((offset + 1)) | head -n $limit || echo 'No matching entries found'";
        } else {
          // Чтение последних N строк с offset
          if (offset > 0) {
            return "cat ~/.solagent/actions.log 2>/dev/null | tail -n +\$((offset + 1)) | head -n $limit || echo 'No actions log found'";
          } else {
            // Просто последние limit строк
            return "cat ~/.solagent/actions.log 2>/dev/null | tail -n $limit || echo 'No actions log found'";
          }
        }

      default:
        throw ArgumentError('Unknown tool: ${tool.name}');
    }
  }
}
