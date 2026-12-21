import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/prompts/agent_prompts.dart';
import 'package:sol_agent/tools/agent_mode.dart';
import 'package:sol_agent/tools/tool.dart';

void main() {
  group('ToolRegistry', () {
    test('contains run_command and resolves it by name', () {
      final tool = ToolRegistry.byName('run_command');
      expect(tool, isNotNull);
      expect(tool!.name, 'run_command');
      expect(tool.isDangerous, isFalse);
      expect(tool.parameters['required'], contains('command'));
    });

    test('returns null for unknown tool (no throw)', () {
      expect(ToolRegistry.byName('does_not_exist'), isNull);
    });
  });

  group('AgentPrompts', () {
    test('describes run_command for function calling', () {
      expect(AgentPrompts.toolDescriptions['run_command'], isNotEmpty);
      expect(AgentPrompts.systemPrompt, contains('run_command'));
      expect(AgentPrompts.researchPrompt, contains('run_command'));
      expect(AgentPrompts.diagnosticsPrompt, contains('run_command'));
    });

    test('research/diagnostics prompts are distinct from chat prompt', () {
      expect(AgentPrompts.researchPrompt, isNot(equals(AgentPrompts.systemPrompt)));
      expect(
        AgentPrompts.diagnosticsPrompt,
        isNot(equals(AgentPrompts.systemPrompt)),
      );
    });
  });

  group('AgentMode', () {
    test('default iteration budgets', () {
      expect(AgentMode.consultant.defaultMaxIterations, greaterThanOrEqualTo(8));
      expect(AgentMode.research.defaultMaxIterations, greaterThan(10));
      expect(AgentMode.diagnostics.defaultMaxIterations, greaterThan(10));
    });

    test('ids are stable', () {
      expect(AgentMode.consultant.id, 'consultant');
      expect(AgentMode.research.id, 'research');
      expect(AgentMode.diagnostics.id, 'diagnostics');
    });
  });
}
