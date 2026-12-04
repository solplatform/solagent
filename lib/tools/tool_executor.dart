import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../ssh/ssh_client_service.dart';
import '../ssh/ssh_errors.dart';
import '../models/server_profile.dart';
import 'tool.dart';

/// Результат выполнения инструмента
class ToolResult {
  final Tool tool;
  final bool success;
  final String output;
  final String? error;

  const ToolResult({
    required this.tool,
    required this.success,
    required this.output,
    this.error,
  });

  @override
  String toString() =>
      'ToolResult(tool=${tool.name}, success=$success, output=${output.length} chars)';
}

/// Сервис для выполнения tools на сервере через SSH.
///
/// Tools выполняются на сервере пользователя через SSH-соединение из Flutter.
/// Не на бэкенде.
class ToolExecutor {
  final SshClientService _sshService;

  const ToolExecutor(this._sshService);

  /// Выполнить инструмент на сервере
  Future<ToolResult> execute(
    Tool tool,
    Map<String, dynamic> parameters,
  ) async {
    try {
      final command = _buildCommand(tool, parameters);
      debugPrint('Executing tool: ${tool.name} — $command');

      final result = await _sshService.runCommand(command);

      if (result.exitCode == 0) {
        return ToolResult(
          tool: tool,
          success: true,
          output: result.stdout,
        );
      } else {
        return ToolResult(
          tool: tool,
          success: false,
          output: result.stdout,
          error: result.stderr,
        );
      }
    } on SshConnectionException catch (e) {
      debugPrint('Tool execution SSH error: ${e.rawMessage}');
      return ToolResult(
        tool: tool,
        success: false,
        output: '',
        error: e.rawMessage,
      );
    } catch (e) {
      debugPrint('Tool execution error: $e');
      return ToolResult(
        tool: tool,
        success: false,
        output: '',
        error: e.toString(),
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

      default:
        throw ArgumentError('Unknown tool: ${tool.name}');
    }
  }
}
