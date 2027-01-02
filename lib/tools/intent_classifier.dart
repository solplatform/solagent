import 'package:flutter/foundation.dart';

import '../../features/chat/chat_service.dart';

/// Intent classifier — LLM-based replacement for hardcoded substring
/// matching in `isKnowledgeQuestion()`.
///
/// Uses [ChatService] with a `classify_intent` tool and
/// `tool_choice: required` to force the LLM to return a structured
/// [is_knowledge: bool] decision.
class IntentClassifier {
  /// Classify whether [question] is a knowledge/configuration/installation/
  /// troubleshooting question that needs RAG.
  ///
  /// Returns `true` when the question is about installing, configuring,
  /// troubleshooting, or otherwise needs domain knowledge.
  /// Returns `false` for general chit-chat, simple factual questions, etc.
  Future<bool> isKnowledgeQuestion(
    String question, {
    required ChatService chatService,
    required String providerId,
    required String apiKey,
    required String model,
    required String baseUrl,
  }) async {
    final classifyTool = <String, dynamic>{
      'type': 'function',
      'function': {
        'name': 'classify_intent',
        'description':
            'Classify whether the user question needs RAG (knowledge base retrieval).',
        'parameters': {
          'type': 'object',
          'properties': {
            'is_knowledge': {
              'type': 'boolean',
              'description':
                  'true if the question is about installation, configuration, troubleshooting, setup, or needs domain knowledge; false for general chit-chat or simple factual questions.',
            },
          },
          'required': ['is_knowledge'],
        },
      },
    };

    final messages = <Map<String, dynamic>>[
      {
        'role': 'system',
        'content':
            'You are an intent classifier. Your ONLY job is to decide whether the user\'s question needs domain knowledge (RAG retrieval) to answer correctly. Answer with the classify_intent tool. Return is_knowledge: true for installation, configuration, troubleshooting, setup, deployment, how-to, error/symptom reports, or questions requiring domain-specific documentation. Return is_knowledge: false for general chit-chat, greetings, simple factual questions (like "how much memory", "what time", "list files"), math, translation, code review, or questions that don\'t require domain-specific documentation.',
      },
      {
        'role': 'user',
        'content': question,
      },
    ];

    try {
      final response = await chatService.sendMessage(
        messages: messages,
        apiKey: apiKey,
        model: model,
        baseUrl: baseUrl,
        providerId: providerId,
        tools: [classifyTool],
      );

      if (response.hasToolCalls) {
        final tc = response.toolCalls.first;
        if (tc.name == 'classify_intent') {
          final args = tc.arguments;
          if (args['is_knowledge'] is bool) {
            return args['is_knowledge'] as bool;
          }
          if (args['is_knowledge'] is String) {
            return args['is_knowledge'].toString().toLowerCase() == 'true';
          }
        }
      }

      // Fallback: no tool call — assume not knowledge (safer default)
      return false;
    } catch (e) {
      // Classifier failure — fall back to substring matching
      debugPrint('[IntentClassifier] LLM call failed, falling back to substrings: $e');
      return _fallbackIsKnowledgeQuestion(question);
    }
  }

  /// Fallback substring matching (same logic as the original isKnowledgeQuestion).
  /// Used when the LLM call fails.
  static bool _fallbackIsKnowledgeQuestion(String q) {
    final lower = q.toLowerCase();
    const markers = <String>[
      'установ', 'настрой', 'план', 'как ', 'install', 'setup', 'configure',
      'configur', 'knowledge', 'документ',
      'не могу', 'не работает', 'не запуска', 'не отвеча', 'не подходит',
      'ошибка', 'проблем', 'неверн', 'почему', 'почин', 'исправ', 'сброс',
      'reset', 'пароль', 'логин', 'войти', 'зайти', 'вход', 'доступ',
      'диагност', 'diagnos', 'troubleshoot', 'error', 'fail',
      '401', '403', '404',
    ];
    return markers.any(lower.contains);
  }
}
