import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/tools/agent_provider.dart';

void main() {
  const args = {'command': 'uptime'};
  const result = {'result': 'up 1 day', 'exitCode': 0, 'success': true};

  group('buildToolHistoryMessages', () {
    test('OpenAI-совместимые провайдеры: tool_calls + role:tool', () {
      final msgs = buildToolHistoryMessages(
        legacyFunctionCall: false,
        id: 'call_1',
        name: 'run_command',
        arguments: args,
        result: result,
      );
      expect(msgs, hasLength(2));

      // assistant: tool_calls, arguments — JSON-строка
      final assistant = msgs[0];
      expect(assistant['role'], 'assistant');
      expect(assistant.containsKey('function_call'), isFalse);
      final toolCalls = assistant['tool_calls'] as List;
      expect(toolCalls, hasLength(1));
      final call = toolCalls.single as Map<String, dynamic>;
      expect(call['id'], 'call_1');
      expect(call['type'], 'function');
      final fn = call['function'] as Map<String, dynamic>;
      expect(fn['name'], 'run_command');
      expect(fn['arguments'], isA<String>());
      expect(jsonDecode(fn['arguments'] as String), args);

      // tool: tool_call_id + JSON-результат
      final tool = msgs[1];
      expect(tool['role'], 'tool');
      expect(tool['tool_call_id'], 'call_1');
      expect(jsonDecode(tool['content'] as String), result);
    });

    test('GigaChat: legacy function_call + role:function', () {
      final msgs = buildToolHistoryMessages(
        legacyFunctionCall: true,
        id: 'call_1',
        name: 'run_command',
        arguments: args,
        result: result,
      );
      expect(msgs, hasLength(2));

      final assistant = msgs[0];
      expect(assistant['role'], 'assistant');
      expect(assistant.containsKey('tool_calls'), isFalse);
      final fnCall = assistant['function_call'] as Map<String, dynamic>;
      expect(fnCall['id'], 'call_1');
      expect(fnCall['name'], 'run_command');
      expect(fnCall['arguments'], args);

      final fnMsg = msgs[1];
      expect(fnMsg['role'], 'function');
      expect(fnMsg['name'], 'run_command');
      expect(jsonDecode(fnMsg['content'] as String), result);
    });
  });
}
