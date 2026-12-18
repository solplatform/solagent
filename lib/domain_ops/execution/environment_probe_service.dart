import 'server_command_runner.dart';

/// Факты о среде сервера, собранные детерминированно (read-only).
///
/// Используются как стартовый контекст для режимов «Исследование среды»
/// и «Диагностика», чтобы модель не тратила итерации на базовую разведку.
class EnvironmentFacts {
  final Map<String, String> sections;
  final DateTime collectedAt;

  const EnvironmentFacts({
    required this.sections,
    required this.collectedAt,
  });

  String get os => sections['OS'] ?? '';
  String get kernel => sections['KERNEL'] ?? '';
  String get user => sections['USER'] ?? '';
  String get id => sections['ID'] ?? '';
  String get sudo => sections['SUDO'] ?? '';
  String get resources => sections['RESOURCES'] ?? '';
  String get systemdFailed => sections['SYSTEMD_FAILED'] ?? '';
  String get systemdRunning => sections['SYSTEMD_RUNNING'] ?? '';
  String get ports => sections['PORTS'] ?? '';
  String get host => sections['HOST'] ?? '';
  String get resolv => sections['RESOLV'] ?? '';
  String get components => sections['COMPONENTS'] ?? '';
  String get docker => sections['DOCKER'] ?? '';
  String get configs => sections['CONFIGS'] ?? '';

  bool get isEmpty => sections.entries
      .where((e) => e.key != 'ERROR')
      .every((e) => e.value.trim().isEmpty);

  String get error => sections['ERROR'] ?? '';

  String get _collectedLabel =>
      collectedAt.toUtc().toIso8601String().split('.').first;

  /// Текст для вставки в системный промпт / контекст LLM.
  ///
  /// [stale] — если передан, в тег добавляется атрибут `stale="true|false"`,
  /// чтобы модель понимала, что факты могли устареть.
  String toPromptText({int maxLength = 20000, bool? stale}) {
    final staleAttr =
        stale == null ? '' : ' stale="${stale ? 'true' : 'false'}"';
    final buffer = StringBuffer()
      ..writeln('<environment_facts collected_at="$_collectedLabel"$staleAttr '
          'note="collected automatically via SSH (read-only baseline)">');
    void add(String title, String value) {
      final v = value.trim();
      if (v.isEmpty) return;
      buffer.writeln('[$title]');
      buffer.writeln(v);
    }

    add('os-release', os);
    add('kernel', kernel);
    add('whoami', user);
    add('id', id);
    add('sudo', sudo);
    add('resources', resources);
    add('systemd_failed', systemdFailed);
    add('systemd_running', systemdRunning);
    add('listening_ports', ports);
    add('hostname', host);
    add('resolv.conf', resolv);
    add('components', components);
    add('docker_ps', docker);
    add('config_dirs', configs);
    final probeError = error.trim();
    if (probeError.isNotEmpty) {
      buffer.writeln('[probe_error]');
      buffer.writeln(probeError);
    }
    buffer.writeln('</environment_facts>');

    final text = buffer.toString();
    if (text.length <= maxLength) return text;
    return '${text.substring(0, maxLength)}\n... [environment_facts truncated]';
  }
}

/// Собирает базовые факты о среде сервера одним SSH-вызовом (read-only).
class EnvironmentProbeService {
  final ServerCommandRunner runner;

  EnvironmentProbeService(this.runner);

  static const String _script = r'''
echo "@@OS@@"
(cat /etc/os-release 2>&1 || true)
echo "@@KERNEL@@"
(uname -a 2>&1 || true)
echo "@@USER@@"
(whoami 2>&1 || true)
echo "@@ID@@"
(id 2>&1 || true)
echo "@@SUDO@@"
(sudo -n true 2>/dev/null && echo sudo_nopasswd=yes || echo sudo_nopasswd=no)
echo "@@RESOURCES@@"
(free -m 2>&1 || true)
(df -h 2>&1 | head -20 || true)
echo "nproc=$(nproc 2>/dev/null || echo unknown)"
(uptime 2>&1 || true)
echo "@@SYSTEMD_FAILED@@"
(systemctl --failed --plain --no-legend --no-pager 2>&1 | head -20 || true)
echo "@@SYSTEMD_RUNNING@@"
(systemctl list-units --type=service --state=running --plain --no-legend --no-pager 2>&1 | head -40 || true)
echo "@@PORTS@@"
(ss -tlnp 2>&1 | head -80 || true)
echo "@@HOST@@"
(hostname -f 2>&1 || true)
echo "@@RESOLV@@"
(cat /etc/resolv.conf 2>&1 | head -20 || true)
echo "@@COMPONENTS@@"
(command -v docker nginx redis-cli mysql mariadb psql turnserver curl wget unzip tar 2>&1 || true)
(docker --version 2>&1 || true)
echo "@@DOCKER@@"
(docker ps -a --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}' 2>&1 | head -40 || true)
echo "@@CONFIGS@@"
(ls -1 /etc 2>&1 | head -60 || true)
echo "--- systemd_units"
(ls -1 /etc/systemd/system 2>/dev/null | head -40 || true)
echo "@@END@@"
''';

  static final RegExp _markerRe = RegExp(r'^@@([A-Z_]+)@@$');

  /// Выполнить разведку и вернуть структурированные факты.
  ///
  /// Никогда не бросает исключение: при ошибке возвращает пустые факты
  /// (raw-вывод ошибки кладётся в секцию ERROR).
  Future<EnvironmentFacts> collect({
    Duration timeout = const Duration(seconds: 45),
  }) async {
    try {
      final result = await runner.run(_script).timeout(timeout);
      final raw = '${result.stdout}${result.stderr}';
      final sections = _parseSections(raw);
      return EnvironmentFacts(
        sections: sections,
        collectedAt: DateTime.now(),
      );
    } catch (e) {
      return EnvironmentFacts(
        sections: {'ERROR': e.toString()},
        collectedAt: DateTime.now(),
      );
    }
  }

  static Map<String, String> _parseSections(String raw) {
    final sections = <String, String>{};
    String? current;
    final buffer = <String>[];
    void flush() {
      final name = current;
      if (name == null) return;
      sections[name] = buffer.join('\n').trim();
      buffer.clear();
    }

    for (final line in raw.split('\n')) {
      final match = _markerRe.firstMatch(line.trim());
      if (match != null) {
        flush();
        final name = match.group(1)!;
        current = name == 'END' ? null : name;
        continue;
      }
      if (current != null) buffer.add(line);
    }
    flush();
    return sections;
  }
}
