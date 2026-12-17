import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/domain_ops/models/command_result.dart';
import 'package:sol_agent/domain_ops/parsing/markdown_command_extractor.dart';
import 'package:sol_agent/domain_ops/parsing/placeholder_resolver.dart';
import 'package:sol_agent/domain_ops/parsing/plan_parser.dart';
import 'package:sol_agent/features/installer/models/installer_step.dart';
import 'package:sol_agent/features/installer/models/installer_step_status.dart';
import 'package:sol_agent/features/installer/parsing/installer_plan_parser.dart';
import 'package:sol_agent/features/installer/parsing/llm_fix_response_parser.dart';

void main() {
  group('PlanParser', () {
    test('parses numbered plan lines with checkCommand', () {
      const plan = '''# Flexisip Plan — 8 Steps

Plan: 8 steps with checkCommand.
1. Сервер: Docker, Go | `command -v docker`
2. MySQL | `sudo mysql -e 'SHOW TABLES FROM xmobile_sip' 2>/dev/null | grep -q accounts`
3. Redis (Registrar) | `redis-cli ping`
''';
      final steps = PlanParser().parse(plan);
      expect(steps, hasLength(3));
      expect(steps[0].step, 1);
      expect(steps[0].title, 'Сервер: Docker, Go');
      expect(steps[0].checkCommand, 'command -v docker');
      expect(steps[1].title, 'MySQL');
      expect(
        steps[1].checkCommand,
        "sudo mysql -e 'SHOW TABLES FROM xmobile_sip' 2>/dev/null | grep -q accounts",
      );
      expect(steps[2].checkCommand, 'redis-cli ping');
    });

    test('InstallerPlanParser builds InstallerStep without commands', () {
      const plan = '1. Docker | `command -v docker`\n2. Redis | `redis-cli ping`\n';
      final steps = InstallerPlanParser().parse(plan);
      expect(steps, hasLength(2));
      expect(steps.first, isA<InstallerStep>());
      expect(steps.first.step, 1);
      expect(steps.first.commands, isEmpty);
      expect(steps.first.checkCommand, 'command -v docker');
    });
  });

  group('MarkdownCommandExtractor', () {
    test('extracts top-level bash blocks and preserves heredocs', () {
      const chunk = '''Шаг 2: Создание таблиц

```bash
sudo mysql <<'SQL'
CREATE TABLE t (id INT);
SQL
```

> **Примечание:** необязательный пример
> ```bash
> echo should_not_run
> ```
''';
      final commands =
          MarkdownCommandExtractor().extract([chunk]);
      expect(commands, hasLength(1));
      expect(commands.single, contains("sudo mysql <<'SQL'"));
      expect(commands.single, contains('CREATE TABLE t (id INT);'));
      expect(commands.single, isNot(contains('should_not_run')));
    });

    test('returns nothing when no top-level bash blocks', () {
      const chunk = 'Просто текст\n```text\nnoop\n```\n';
      expect(MarkdownCommandExtractor().extract([chunk]), isEmpty);
    });
  });

  group('PlaceholderResolver', () {
    final resolver = PlaceholderResolver();

    test('finds unique placeholder names in order', () {
      expect(
        resolver.names('a <domain> b <app-password> c <domain>'),
        ['domain', 'app-password'],
      );
    });

    test('resolves all placeholders via ask callback', () async {
      final asked = <String>[];
      final result = await resolver.resolveAll(
        'sudo certbot --nginx -d <domain> -m admin@<domain> <missing>',
        (name) async {
          asked.add(name);
          return name == 'missing' ? 'X' : name;
        },
      );
      expect(asked, ['domain', 'missing']);
      expect(result, 'sudo certbot --nginx -d domain -m admin@domain X');
    });

    test('substituteKnown only replaces known values', () {
      expect(
        resolver.substituteKnown(
          'domain=<domain> pass=<app-password>',
          {'domain': 'sip.example.com'},
        ),
        'domain=sip.example.com pass=<app-password>',
      );
    });
  });

  group('LlmFixResponseParser', () {
    final parser = LlmFixResponseParser();

    test('parses strict JSON', () {
      final d = parser.parse(
        '{"action":"retry","fixed_command":"sudo apt install -y mysql-server","reason":"missing package"}',
      );
      expect(d.action.name, 'retry');
      expect(d.fixedCommand, 'sudo apt install -y mysql-server');
      expect(d.reason, 'missing package');
    });

    test('parses invalid JSON with single quotes and fences', () {
      final d = parser.parse(
        "```json\n{'action': 'skip', 'fixed_command': '', 'reason': 'not critical'}\n```",
      );
      expect(d.action.name, 'skip');
      expect(d.fixedCommand, '');
      expect(d.reason, 'not critical');
    });
  });

  test('status helpers', () {
    expect(InstallerStepStatus.completed.isDone, isTrue);
    expect(InstallerStepStatus.running.isBusy, isTrue);
    expect(parseInstallerStepStatus('retried'), InstallerStepStatus.retried);
    expect(parseInstallerStepStatus('bogus'), InstallerStepStatus.pending);
    const r = CommandResult(stdout: '', stderr: '', exitCode: 0);
    expect(r.success, isTrue);
  });
}
