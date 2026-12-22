import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/data/llm_profile_store.dart';
import 'package:sol_agent/features/chat/chat_service.dart';
import 'package:sol_agent/features/settings/settings_provider.dart';

void main() {
  const messages = [
    {'role': 'user', 'content': 'привет'},
  ];
  const tools = [
    {
      'type': 'function',
      'function': {
        'name': 'get_weather',
        'description': 'weather',
        'parameters': {'type': 'object', 'properties': {}},
      },
    },
  ];

  group('ChatService.buildRequestBody', () {
    test('OpenAI/OpenRouter/xAI/DeepSeek без tools — без tool_choice и functions',
        () {
      for (final providerId in ['openai', 'openrouter', 'grok', 'deepseek']) {
        final body = ChatService.buildRequestBody(
          providerId: providerId,
          model: 'test-model',
          messages: messages,
        );
        expect(body['model'], 'test-model', reason: providerId);
        expect(body['messages'], messages, reason: providerId);
        expect(body['stream'], false, reason: providerId);
        // tool_choice без tools → 400 у OpenAI/OpenRouter/xAI
        expect(body.containsKey('tool_choice'), isFalse, reason: providerId);
        expect(body.containsKey('tools'), isFalse, reason: providerId);
        expect(body.containsKey('functions'), isFalse, reason: providerId);
        expect(body.containsKey('function_call'), isFalse, reason: providerId);
      }
    });

    test('tools → tools + tool_choice, legacy functions только у GigaChat', () {
      for (final providerId in ['openai', 'openrouter', 'grok', 'deepseek']) {
        final body = ChatService.buildRequestBody(
          providerId: providerId,
          model: 'test-model',
          messages: messages,
          tools: tools,
        );
        expect(body['tools'], tools, reason: providerId);
        expect(body['tool_choice'], 'auto', reason: providerId);
        expect(body.containsKey('functions'), isFalse, reason: providerId);
        expect(body.containsKey('function_call'), isFalse, reason: providerId);
      }
    });

    test('GigaChat: function_call/tool_choice всегда, functions — с tools', () {
      final noTools = ChatService.buildRequestBody(
        providerId: 'gigachat',
        model: 'GigaChat-2-Max',
        messages: messages,
      );
      expect(noTools['function_call'], 'auto');
      expect(noTools['tool_choice'], 'auto');
      expect(noTools.containsKey('functions'), isFalse);

      final withTools = ChatService.buildRequestBody(
        providerId: 'gigachat',
        model: 'GigaChat-2-Max',
        messages: messages,
        tools: tools,
      );
      expect(withTools['tool_choice'], 'auto');
      expect(withTools['function_call'], 'auto');
      expect(withTools['tools'], tools);
      final fnNames =
          (withTools['functions'] as List).map((f) => f['name']).toList();
      expect(fnNames, ['get_weather']);
    });

    test('GigaChat с вложением добавляет get_file_content в functions', () {
      final body = ChatService.buildRequestBody(
        providerId: 'gigachat',
        model: 'GigaChat-2-Max',
        messages: const [
          {
            'role': 'user',
            'content': 'что в файле?',
            'attachments': ['file-1'],
          },
        ],
        tools: tools,
      );
      final fnNames =
          (body['functions'] as List).map((f) => f['name']).toList();
      expect(fnNames, containsAll(['get_weather', 'get_file_content']));
    });
  });

  group('ChatApiResponse.fromJson', () {
    test('OpenAI / DeepSeek / xAI / OpenRouter: choices[0].message.content', () {
      final r = ChatApiResponse.fromJson({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': 'ответ'},
          },
        ],
      });
      expect(r.answer, 'ответ');
      expect(r.hasToolCalls, isFalse);
    });

    test('OpenAI tool_calls (arguments — JSON-строка)', () {
      final r = ChatApiResponse.fromJson({
        'choices': [
          {
            'message': {
              'role': 'assistant',
              'content': null,
              'tool_calls': [
                {
                  'id': 'call_1',
                  'type': 'function',
                  'function': {
                    'name': 'run_command',
                    'arguments': '{"command":"uptime"}',
                  },
                },
              ],
            },
          },
        ],
      });
      expect(r.hasToolCalls, isTrue);
      expect(r.toolCalls.single.id, 'call_1');
      expect(r.toolCalls.single.name, 'run_command');
      expect(r.toolCalls.single.arguments, {'command': 'uptime'});
    });

    test('GigaChat legacy function_call (arguments — объект)', () {
      final r = ChatApiResponse.fromJson({
        'choices': [
          {
            'message': {
              'role': 'assistant',
              'content': '',
              'function_call': {
                'name': 'run_command',
                'arguments': {'command': 'uptime'},
              },
            },
          },
        ],
      });
      expect(r.hasToolCalls, isTrue);
      expect(r.toolCalls.single.name, 'run_command');
      expect(r.toolCalls.single.arguments, {'command': 'uptime'});
    });
  });

  group('builtInPresets', () {
    test('у всех провайдеров https baseUrl, /models, /chat/completions', () {
      for (final p in builtInPresets) {
        expect(p.baseUrl, startsWith('https://'), reason: p.id);
        expect(p.baseUrl.endsWith('/'), isFalse, reason: p.id);
        expect(p.modelsEndpoint, '/models', reason: p.id);
        expect(p.chatEndpoint, '/chat/completions', reason: p.id);
        expect(p.defaultModel, isNotEmpty, reason: p.id);
        expect(p.authProtocol, isNot(AuthProtocol.none), reason: p.id);
      }
    });

    test('grok использует актуальную модель и base URL', () {
      final grok = builtInPresets.firstWhere((p) => p.id == 'grok');
      expect(grok.baseUrl, 'https://api.grok.com/v1');
      expect(grok.defaultModel, 'grok-4.7');
    });
  });

  group('migrateLegacyModelId', () {
    test('старые модели Grok → grok-4.7', () {
      for (final old in [
        'grok-3',
        'grok-3-mini',
        'grok-2-1212',
        'grok-beta',
      ]) {
        expect(migrateLegacyModelId('grok', old), 'grok-4.7', reason: old);
      }
      expect(migrateLegacyModelId('grok', 'grok-4.7'), 'grok-4.7');
    });

    test('другие провайдеры не трогаем', () {
      expect(migrateLegacyModelId('openai', 'gpt-4o'), 'gpt-4o');
      expect(migrateLegacyModelId('deepseek', 'deepseek-chat'),
          'deepseek-chat');
      expect(migrateLegacyModelId('gigachat', 'GigaChat-2-Max'),
          'GigaChat-2-Max');
      expect(migrateLegacyModelId('openrouter', 'openai/gpt-4o'),
          'openai/gpt-4o');
    });
  });
}
