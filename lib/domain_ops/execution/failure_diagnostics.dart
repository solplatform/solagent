import 'server_command_runner.dart';

/// Собирает диагностику окружения при падении команды, чтобы LLM мог
/// предложить исправление на основе фактов (пользователь, sudo, права на пути).
class FailureDiagnostics {
  final ServerCommandRunner runner;

  FailureDiagnostics(this.runner);

  static final _pathPattern = RegExp(r'(?<![\w.-])/(?:[\w.@+-]+/)*[\w.@+-]+');

  /// Извлечь абсолютные пути из текста команды (для `ls -ld`).
  static List<String> extractPaths(String command) {
    final paths = <String>[];
    for (final match in _pathPattern.allMatches(command)) {
      final path = match.group(0)!;
      if (path == '/' || path.startsWith('/dev/')) continue;
      if (!paths.contains(path)) paths.add(path);
    }
    return paths;
  }

  Future<String> collect({
    required String command,
    required String output,
  }) async {
    final paths = extractPaths(command).take(8).toList();
    final quotedPaths = paths
        .map((p) => "'${p.replaceAll("'", "'\\''")}'")
        .join(' ');

    final script = StringBuffer()
      ..writeln('echo "whoami: \$(whoami)"')
      ..writeln('echo "id: \$(id)"')
      ..writeln('echo "pwd: \$(pwd)"')
      ..writeln('echo "tools: \$(command -v curl 2>/dev/null) \$(command -v wget 2>/dev/null) \$(command -v unzip 2>/dev/null) \$(command -v tar 2>/dev/null)"')
      ..writeln(
        'sudo -n true 2>/dev/null && echo "sudo_nopasswd: yes" '
        '|| echo "sudo_nopasswd: no"',
      );
    if (quotedPaths.isNotEmpty) {
      script.writeln(
        'for p in $quotedPaths; do echo "--- \$p"; '
        'ls -ld "\$p" 2>&1 || true; done',
      );
    }
    script.writeln(
      'echo "--- failed_units"; '
      'systemctl --failed --plain --no-legend --no-pager 2>/dev/null | head -5',
    );
    script.writeln(
      'for u in \$(systemctl --failed --plain --no-legend --no-pager 2>/dev/null '
      '| awk \'{print \$1}\' | head -5); do '
      'echo "--- journal \$u"; '
      'sudo -n journalctl -u "\$u" -n 15 --no-pager 2>&1 | tail -15; done',
    );

    try {
      final result = await runner
          .run(script.toString())
          .timeout(const Duration(seconds: 20));
      final text = '${result.stdout}${result.stderr}'.trim();
      return text.length > 6000 ? '${text.substring(0, 6000)}...' : text;
    } catch (e) {
      return 'diagnostics error: $e';
    }
  }
}
