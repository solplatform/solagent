import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/tools/agent_provider.dart';

void main() {
  group('isKnowledgeQuestion', () {
    test('how-to / install / config questions trigger knowledge lookup', () {
      expect(isKnowledgeQuestion('Как установить Flexisip на сервер?'), isTrue);
      expect(isKnowledgeQuestion('installation plan step by step'), isTrue);
      expect(isKnowledgeQuestion('how to configure push FCM'), isTrue);
      expect(isKnowledgeQuestion('покажи документ про coturn'), isTrue);
    });

    test('symptom / error questions trigger knowledge lookup', () {
      // Кейс: не удаётся войти под admin — RAG должен вызваться до перебора команд.
      expect(
        isKnowledgeQuestion(
          'Не могу зайти под admin, пишет логин или пароль неверные',
        ),
        isTrue,
      );
      expect(isKnowledgeQuestion('не работает push после ребута'), isTrue);
      expect(isKnowledgeQuestion('вход admin даёт 401 invalid credentials'), isTrue);
      expect(isKnowledgeQuestion('troubleshoot: REGISTER 403'), isTrue);
      expect(isKnowledgeQuestion('почему нет регистраций?'), isTrue);
    });

    test('pure server-state questions do not force RAG', () {
      expect(isKnowledgeQuestion('сколько свободной памяти?'), isFalse);
      expect(isKnowledgeQuestion('покажи список контейнеров'), isFalse);
    });
  });
}
