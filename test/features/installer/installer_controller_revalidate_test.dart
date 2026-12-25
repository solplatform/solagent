import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sol_agent/domain_ops/data/rag_documents_source.dart';
import 'package:sol_agent/domain_ops/execution/server_command_runner.dart';
import 'package:sol_agent/domain_ops/models/command_result.dart';
import 'package:sol_agent/features/installer/controller/installer_controller.dart';
import 'package:sol_agent/features/installer/data/installer_state_store.dart';
import 'package:sol_agent/features/installer/models/installer_plan.dart';
import 'package:sol_agent/features/installer/models/installer_step.dart';
import 'package:sol_agent/features/installer/models/installer_step_status.dart';
import 'package:sol_agent/features/installer/models/llm_fix_decision.dart';
import 'package:sol_agent/features/installer/services/installer_parameter_service.dart';
import 'package:sol_agent/features/installer/services/installer_plan_builder.dart';
import 'package:sol_agent/features/installer/services/llm_fix_service.dart';
import 'package:sol_agent/models/domain.dart';
import 'package:sol_agent/models/server_profile.dart';

class _FakeRunner implements ServerCommandRunner {
  @override
  Future<CommandResult> run(String command) async {
    if (command.contains('test -f /missing')) {
      return const CommandResult(stdout: '', stderr: '', exitCode: 1);
    }
    return const CommandResult(stdout: '', stderr: '', exitCode: 0);
  }

  @override
  Future<bool> isRoot() async => false;
}

class _FakeRagSource implements RagDocumentsSource {
  @override
  Future<List<RagDocument>> retrieve({
    required String domain,
    required String question,
    int k = 4,
  }) async {
    if (question.contains('about')) {
      return const [
        RagDocument(
          source: '00-about.md',
          text: 'Проверено на Ubuntu и Debian.',
        ),
      ];
    }
    if (question.contains('installation plan')) {
      return const [
        RagDocument(
          source: '00-plan.md',
          text: '1. Base|`true`\n2. Chat|`test -f /missing`\n',
        ),
      ];
    }
    return const [];
  }
}

class _NoopLlmFixService implements LlmFixService {
  @override
  Future<LlmFixDecision?> suggestFix({
    required Domain domain,
    required String command,
    required int? exitCode,
    required String output,
    List<String> previousCommands = const [],
    String? stepTitle,
    String diagnostics = '',
    String ragDocuments = '',
  }) async =>
      null;
}

void main() {
  test('resume shows about and resets persisted done statuses if check fails',
      () async {
    SharedPreferences.setMockInitialValues({});
    final domain = Domain(
      id: 'd1',
      name: 'Flexisip',
      value: 'flexisip',
      createdAt: DateTime(2026, 12, 17),
    );
    final profile = ServerProfile(
      id: 'p1',
      label: 'Test',
      host: 'sip.solplatform.pro',
      username: 'serj',
      keyId: 'k1',
      createdAt: DateTime(2026, 12, 17),
    );
    final store = InstallerStateStore();
    final persistedPlan = InstallerPlan(
      domain: domain,
      backendUrl: 'http://127.0.0.1:8000',
      steps: [
        InstallerStep(step: 1, title: 'Base', checkCommand: 'true'),
        InstallerStep(step: 2, title: 'Chat', checkCommand: 'test -f /missing'),
      ],
    );
    await store.save(profile.id, persistedPlan, {
      1: InstallerStepStatus.completed,
      2: InstallerStepStatus.completed,
    });

    final controller = InstallerController(
      profile: profile,
      stateStore: store,
      planBuilder: InstallerPlanBuilder(
        sourceFactory: (_) => _FakeRagSource(),
      ),
      sourceFactory: (_) => _FakeRagSource(),
      parameters: InstallerParameterService(
        requester: (_) async => 'sip.solplatform.pro',
      ),
      llmFixService: _NoopLlmFixService(),
      confirmDangerous: (_, __) async => true,
    );
    controller.attachRunner(_FakeRunner());

    await controller.initialize(domain);

    expect(controller.progressFor(1).status, InstallerStepStatus.completed);
    expect(controller.progressFor(2).status, InstallerStepStatus.pending);
    expect(
      controller.notices.any((n) => n.message.contains('Проверено на Ubuntu')),
      isTrue,
    );
    expect(
      controller.notices.any((n) => n.message.contains('статус сброшен')),
      isTrue,
    );
  });
}
