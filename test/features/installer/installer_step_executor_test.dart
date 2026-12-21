import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/domain_ops/data/rag_documents_source.dart';
import 'package:sol_agent/domain_ops/execution/server_command_runner.dart';
import 'package:sol_agent/domain_ops/models/command_result.dart';
import 'package:sol_agent/features/installer/data/installer_rag_repository.dart';
import 'package:sol_agent/features/installer/models/installer_step.dart';
import 'package:sol_agent/features/installer/models/installer_step_status.dart';
import 'package:sol_agent/features/installer/models/llm_fix_decision.dart';
import 'package:sol_agent/features/installer/services/installer_parameter_service.dart';
import 'package:sol_agent/features/installer/services/installer_step_command_provider.dart';
import 'package:sol_agent/features/installer/services/installer_step_executor.dart';
import 'package:sol_agent/features/installer/services/llm_fix_service.dart';
import 'package:sol_agent/models/domain.dart';

class _FakeRunner implements ServerCommandRunner {
  final List<String> commands = [];
  final CommandResult Function(String command, int callIndex) handler;

  _FakeRunner(this.handler);

  @override
  Future<CommandResult> run(String command) async {
    commands.add(command);
    return handler(command, commands.length);
  }

  @override
  Future<bool> isRoot() async => false;
}

class _FakeLlmFixService implements LlmFixService {
  final List<String> commands = [];
  LlmFixDecision? decision;

  @override
  Future<LlmFixDecision?> suggestFix({
    required Domain domain,
    required String command,
    required int? exitCode,
    required String output,
    List<String> previousCommands = const [],
    String? stepTitle,
    String diagnostics = '',
  }) async {
    commands.add(command);
    return decision;
  }
}

class _EmptyRagSource implements RagDocumentsSource {
  @override
  Future<List<RagDocument>> retrieve({
    required String domain,
    required String question,
    int k = 4,
  }) async =>
      const [];
}

class _DocsRagSource implements RagDocumentsSource {
  final List<RagDocument> docs;

  const _DocsRagSource(this.docs);

  @override
  Future<List<RagDocument>> retrieve({
    required String domain,
    required String question,
    int k = 4,
  }) async =>
      docs;
}

class _Hooks {
  final List<InstallerStepStatus> statuses = [];
  final List<String> notices = [];
  final List<String> errors = [];
  final List<String> logs = [];

  late final InstallerStepExecutionHooks hooks = InstallerStepExecutionHooks(
    onStatus: statuses.add,
    onLog: logs.add,
    onFixInfo: (_) {},
    onError: errors.add,
    onNotice: (message, kind) => notices.add('${kind.name}: $message'),
    onCommandsLoaded: (_) {},
    confirmDangerous: (_, __) async => true,
  );
}

Domain _domain() => Domain(
      id: 'd1',
      name: 'Flexisip',
      value: 'flexisip',
      createdAt: DateTime(2026, 12, 17),
    );

InstallerStepExecutor _executor({
  required _FakeRunner runner,
  required _FakeLlmFixService llm,
  RagDocumentsSource? ragSource,
}) {
  return InstallerStepExecutor(
    runner: runner,
    commandProvider: InstallerStepCommandProvider(
      rag: InstallerRagRepository(ragSource ?? _EmptyRagSource()),
    ),
    parameters: InstallerParameterService(requester: (_) async => 'x'),
    llmFixService: llm,
  );
}

InstallerStep _step({
  String checkCommand = 'docker ps | grep xmobile-flexisip',
  List<String> commands = const [
    'sudo docker run -d --name xmobile-flexisip etnperlong/flexisip:latest',
  ],
}) {
  return InstallerStep(
    id: 's4',
    step: 4,
    title: 'Flexisip proxy + TLS',
    checkCommand: checkCommand,
    commands: commands,
  );
}

Future<void> _run(
  InstallerStepExecutor executor,
  InstallerStep step,
  _Hooks hooks,
) async {
  await executor.executeStep(
    domain: _domain(),
    step: step,
    isRoot: false,
    hooks: hooks.hooks,
  );
}

void main() {
  test('precheck CheckError fails step without install and without LLM',
      () async {
    final runner = _FakeRunner((command, _) {
      if (command.contains('docker ps')) {
        return const CommandResult(
          stdout: '',
          stderr: 'permission denied while trying to connect to the docker API '
              'at unix:///var/run/docker.sock',
          exitCode: 1,
        );
      }
      return const CommandResult(stdout: '', stderr: 'unexpected', exitCode: 1);
    });
    final llm = _FakeLlmFixService();
    final hooks = _Hooks();

    await _run(_executor(runner: runner, llm: llm), _step(), hooks);

    expect(runner.commands, hasLength(1));
    expect(
      runner.commands.single,
      'sudo docker ps | grep xmobile-flexisip',
      reason: 'checkCommand must run in the same privilege context as install',
    );
    expect(llm.commands, isEmpty);
    expect(hooks.statuses.last, InstallerStepStatus.failed);
    expect(hooks.notices.single, contains('проверка невыполнима'));
    expect(hooks.notices.single, contains('LLM не вызывался'));
  });

  test('precheck NotAchieved -> install -> verify achieved completes step',
      () async {
    var checkCalls = 0;
    final runner = _FakeRunner((command, _) {
      if (command.contains('docker ps')) {
        checkCalls++;
        if (checkCalls == 1) {
          return const CommandResult(stdout: '', stderr: '', exitCode: 1);
        }
        return const CommandResult(
          stdout: 'xmobile-flexisip\n',
          stderr: '',
          exitCode: 0,
        );
      }
      if (command.contains('docker run')) {
        return const CommandResult(
          stdout: 'container-id\n',
          stderr: '',
          exitCode: 0,
        );
      }
      return const CommandResult(stdout: '', stderr: 'unexpected', exitCode: 1);
    });
    final llm = _FakeLlmFixService();
    final hooks = _Hooks();

    await _run(_executor(runner: runner, llm: llm), _step(), hooks);

    expect(
      runner.commands,
      [
        'sudo docker ps | grep xmobile-flexisip',
        'sudo docker run -d --name xmobile-flexisip etnperlong/flexisip:latest',
        'sudo docker ps | grep xmobile-flexisip',
      ],
    );
    expect(llm.commands, isEmpty);
    expect(hooks.statuses, contains(InstallerStepStatus.completed));
  });

  test('verify CheckError fails step without LLM', () async {
    var checkCalls = 0;
    final runner = _FakeRunner((command, _) {
      if (command.contains('docker ps')) {
        checkCalls++;
        if (checkCalls == 1) {
          return const CommandResult(stdout: '', stderr: '', exitCode: 1);
        }
        return const CommandResult(
          stdout: '',
          stderr: 'permission denied',
          exitCode: 1,
        );
      }
      return const CommandResult(stdout: 'ok', stderr: '', exitCode: 0);
    });
    final llm = _FakeLlmFixService();
    final hooks = _Hooks();

    await _run(_executor(runner: runner, llm: llm), _step(), hooks);

    expect(llm.commands, isEmpty);
    expect(hooks.statuses.last, InstallerStepStatus.failed);
    expect(hooks.notices.single, contains('проверка цели невыполнима'));
    expect(hooks.notices.single, contains('LLM не вызывался'));
  });

  test('verify NotAchieved fails step and does not pass checkCommand to LLM',
      () async {
    final runner = _FakeRunner((command, _) {
      if (command.contains('docker ps')) {
        return const CommandResult(stdout: '', stderr: '', exitCode: 1);
      }
      return const CommandResult(stdout: 'ok', stderr: '', exitCode: 0);
    });
    final llm = _FakeLlmFixService();
    final hooks = _Hooks();

    await _run(_executor(runner: runner, llm: llm), _step(), hooks);

    expect(llm.commands, isEmpty);
    expect(hooks.statuses.last, InstallerStepStatus.failed);
    expect(hooks.notices.single, contains('команды выполнены'));
    expect(hooks.notices.single, contains('проверка цели не прошла'));
  });

  test('precheck exception is CheckError: no install and no LLM', () async {
    final runner = _FakeRunner((command, _) {
      throw Exception('SSH timeout');
    });
    final llm = _FakeLlmFixService();
    final hooks = _Hooks();

    await _run(_executor(runner: runner, llm: llm), _step(), hooks);

    expect(runner.commands, hasLength(1));
    expect(llm.commands, isEmpty);
    expect(hooks.statuses.last, InstallerStepStatus.failed);
    expect(hooks.notices.single, contains('проверка невыполнима'));
  });

  test('failed install command still goes to LLM, not checkCommand', () async {
    final runner = _FakeRunner((command, _) {
      if (command.contains('docker ps')) {
        return const CommandResult(stdout: '', stderr: '', exitCode: 1);
      }
      return const CommandResult(
        stdout: '',
        stderr: 'docker: Error response from daemon: Conflict',
        exitCode: 125,
      );
    });
    final llm = _FakeLlmFixService()
      ..decision = const LlmFixDecision(
        action: LlmFixAction.skip,
        fixedCommand: '',
        reason: 'test',
      );
    final hooks = _Hooks();

    await _run(_executor(runner: runner, llm: llm), _step(), hooks);

    expect(llm.commands, hasLength(1));
    expect(
      llm.commands.single,
      'sudo docker run -d --name xmobile-flexisip etnperlong/flexisip:latest',
    );
    expect(llm.commands.single, isNot(contains('docker ps')));
  });

  test('forced update bypasses achieved precheck and reruns install commands',
      () async {
    final runner = _FakeRunner((command, _) {
      if (command.contains('docker ps')) {
        return const CommandResult(
          stdout: 'xmobile-flexisip\n',
          stderr: '',
          exitCode: 0,
        );
      }
      if (command.contains('docker run')) {
        return const CommandResult(stdout: 'ok\n', stderr: '', exitCode: 0);
      }
      return const CommandResult(stdout: '', stderr: 'unexpected', exitCode: 1);
    });
    final llm = _FakeLlmFixService();
    final hooks = _Hooks();

    await _executor(runner: runner, llm: llm).executeStep(
      domain: _domain(),
      step: _step(),
      isRoot: false,
      hooks: hooks.hooks,
      force: true,
    );

    expect(
      runner.commands,
      [
        'sudo docker run -d --name xmobile-flexisip etnperlong/flexisip:latest',
        'sudo docker ps | grep xmobile-flexisip',
      ],
    );
    expect(llm.commands, isEmpty);
    expect(hooks.statuses.last, InstallerStepStatus.completed);
  });

  test('uninstall runs RAG remove commands and marks step pending', () async {
    final runner = _FakeRunner(
      (command, _) =>
          const CommandResult(stdout: 'ok\n', stderr: '', exitCode: 0),
    );
    final llm = _FakeLlmFixService();
    final hooks = _Hooks();
    const ragSource = _DocsRagSource([
      RagDocument(
        source: 'quickstart/uninstall/04-flexisip.md',
        text: '```bash\nsudo docker rm -f xmobile-flexisip\n```',
      ),
    ]);

    await _executor(runner: runner, llm: llm, ragSource: ragSource)
        .uninstallStep(
      domain: _domain(),
      step: _step(),
      isRoot: false,
      hooks: hooks.hooks,
    );

    expect(runner.commands, ['sudo docker rm -f xmobile-flexisip']);
    expect(llm.commands, isEmpty);
    expect(hooks.statuses.last, InstallerStepStatus.pending);
    expect(hooks.notices.last, contains('удалён'));
  });

  test('uninstall fails when RAG has no remove commands', () async {
    final runner = _FakeRunner(
      (command, _) =>
          const CommandResult(stdout: 'ok\n', stderr: '', exitCode: 0),
    );
    final llm = _FakeLlmFixService();
    final hooks = _Hooks();

    await _executor(runner: runner, llm: llm).uninstallStep(
      domain: _domain(),
      step: _step(),
      isRoot: false,
      hooks: hooks.hooks,
    );

    expect(runner.commands, isEmpty);
    expect(llm.commands, isEmpty);
    expect(hooks.statuses.last, InstallerStepStatus.failed);
    expect(hooks.notices.last, contains('не найдены команды удаления'));
  });

  test('uninstall command failure marks step failed without LLM', () async {
    final runner = _FakeRunner(
      (command, _) => const CommandResult(
        stdout: '',
        stderr: 'docker: No such container',
        exitCode: 1,
      ),
    );
    final llm = _FakeLlmFixService();
    final hooks = _Hooks();
    const ragSource = _DocsRagSource([
      RagDocument(
        source: 'quickstart/uninstall/03-redis.md',
        text: '```bash\nsudo docker rm -f xmobile-redis\n```',
      ),
    ]);

    await _executor(runner: runner, llm: llm, ragSource: ragSource)
        .uninstallStep(
      domain: _domain(),
      step: _step(),
      isRoot: false,
      hooks: hooks.hooks,
    );

    expect(runner.commands, ['sudo docker rm -f xmobile-redis']);
    expect(llm.commands, isEmpty);
    expect(hooks.statuses.last, InstallerStepStatus.failed);
    expect(hooks.notices.last, contains('ошибка удаления'));
  });
}
