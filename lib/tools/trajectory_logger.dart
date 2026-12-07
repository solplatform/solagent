import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../ssh/ssh_client_service.dart';

/// Логгер траекторий выполнения инструментов.
///
/// Записывает JSON-lines в файл trajectory.jsonl
/// в директорию application documents.
class TrajectoryLogger {
  static const _fileName = 'trajectory.jsonl';

  Directory? _cacheDir;

  Future<Directory> _getDir() async {
    _cacheDir ??= await getApplicationDocumentsDirectory();
    return _cacheDir!;
  }

  /// Записать результат выполнения инструмента
  Future<void> log({
    required String tool,
    required Map<String, dynamic> args,
    required String command,
    required SshCommandResult result,
    required Duration duration,
  }) async {
    final dir = await _getDir();
    final file = File('${dir.path}/$_fileName');
    final entry = {
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'tool': tool,
      'args': args,
      'command': command,
      'stdout': result.stdout,
      'stderr': result.stderr,
      'exitCode': result.exitCode,
      'durationMs': duration.inMilliseconds,
    };
    await file.writeAsString('${jsonEncode(entry)}\n', mode: FileMode.append);
  }

  /// Записать решение HITL
  Future<void> logHitlDecision({
    required String tool,
    required String command,
    required bool approved,
  }) async {
    final dir = await _getDir();
    final file = File('${dir.path}/$_fileName');
    final entry = {
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'type': 'hitl_decision',
      'tool': tool,
      'command': command,
      'approved': approved,
    };
    await file.writeAsString('${jsonEncode(entry)}\n', mode: FileMode.append);
  }
}
