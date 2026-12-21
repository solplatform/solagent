import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/domain_ops/execution/environment_probe_service.dart';
import 'package:sol_agent/domain_ops/execution/server_command_runner.dart';
import 'package:sol_agent/domain_ops/models/command_result.dart';

class _FakeRunner implements ServerCommandRunner {
  final String stdout;
  final Object? error;
  final List<String> commands = [];

  _FakeRunner({this.stdout = '', this.error});

  @override
  Future<CommandResult> run(String command) async {
    commands.add(command);
    if (error != null) throw error!;
    return CommandResult(stdout: stdout, stderr: '', exitCode: 0);
  }

  @override
  Future<bool> isRoot() async => false;
}

void main() {
  group('EnvironmentProbeService', () {
    test('collects and parses sections from a single SSH call', () async {
      const raw = '''
@@OS@@
NAME="Ubuntu"
VERSION="24.04"
@@KERNEL@@
Linux host 6.8.0 x86_64
@@USER@@
serj
@@ID@@
uid=1000(serj) gid=1000(serj)
@@SUDO@@
sudo_nopasswd=no
@@RESOURCES@@
               total        used
Mem:            3900        1000
@@SYSTEMD_FAILED@@
0 loaded units listed.
@@SYSTEMD_RUNNING@@
ssh.service loaded active running OpenBSD Secure Shell server
@@PORTS@@
LISTEN 0 128 0.0.0.0:22 0.0.0.0:*
@@HOST@@
sip.solplatform.pro
@@RESOLV@@
nameserver 127.0.0.53
@@COMPONENTS@@
/usr/bin/docker
Docker version 27.0.1
@@DOCKER@@
NAMES IMAGE STATUS
@@CONFIGS@@
ls: cannot access '/etc/flexisip': No such file or directory
@@END@@
''';
      final runner = _FakeRunner(stdout: raw);
      final service = EnvironmentProbeService(runner);

      final facts = await service.collect();

      expect(runner.commands, hasLength(1));
      expect(facts.isEmpty, isFalse);
      expect(facts.os, contains('Ubuntu'));
      expect(facts.kernel, contains('Linux'));
      expect(facts.user, 'serj');
      expect(facts.sudo, 'sudo_nopasswd=no');
      expect(facts.ports, contains(':22'));
      expect(facts.components, contains('/usr/bin/docker'));
      expect(facts.configs, contains('/etc/flexisip'));

      final prompt = facts.toPromptText();
      expect(prompt, contains('<environment_facts'));
      expect(prompt, contains('[os-release]'));
      expect(prompt, contains('Ubuntu'));
      expect(prompt, contains('</environment_facts>'));
    });

    test('returns ERROR section instead of throwing on runner failure', () async {
      final runner = _FakeRunner(error: Exception('SSH down'));
      final service = EnvironmentProbeService(runner);

      final facts = await service.collect();

      expect(facts.error, contains('SSH down'));
      expect(facts.isEmpty, isTrue);
    });

    test('toPromptText truncates long output', () async {
      final runner = _FakeRunner(stdout: '@@OS@@\n${'x' * 20000}\n@@END@@');
      final service = EnvironmentProbeService(runner);

      final facts = await service.collect();
      final prompt = facts.toPromptText(maxLength: 100);

      expect(prompt.length, lessThanOrEqualTo(160));
      expect(prompt, contains('environment_facts truncated'));
    });
  });
}
