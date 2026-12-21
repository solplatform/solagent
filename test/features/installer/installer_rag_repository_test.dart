import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/domain_ops/data/rag_documents_source.dart';
import 'package:sol_agent/features/installer/data/installer_rag_repository.dart';
import 'package:sol_agent/features/installer/models/installer_step.dart';
import 'package:sol_agent/models/domain.dart';

class _RecordingRagSource implements RagDocumentsSource {
  final List<String> questions = [];
  final List<RagDocument> docs;

  _RecordingRagSource(this.docs);

  @override
  Future<List<RagDocument>> retrieve({
    required String domain,
    required String question,
    int k = 4,
  }) async {
    questions.add(question);
    return docs;
  }
}

void main() {
  final domain = Domain(
    id: 'd1',
    name: 'Flexisip',
    value: 'flexisip',
    createdAt: DateTime(2026, 12, 17),
  );

  test('completionText asks RAG for the invitation', () async {
    final source = _RecordingRagSource([
      const RagDocument(
        source: 'quickstart/08-6-client-app.md',
        text: 'Установите: https://solplatform.github.io/#apps',
      ),
    ]);
    final rag = InstallerRagRepository(source);

    final text = await rag.completionText(domain);

    expect(text, contains('https://solplatform.github.io/#apps'));
    expect(source.questions.single, contains('invitation'));
    expect(source.questions.single, contains('client app'));
  });

  test('verificationText asks RAG for server check', () async {
    final source = _RecordingRagSource([
      const RagDocument(
        source: 'quickstart/08-7-server-check.md',
        text: 'curl -fsS http://127.0.0.1:8092/health',
      ),
    ]);
    final rag = InstallerRagRepository(source);

    final text = await rag.verificationText(domain);

    expect(text, contains('/health'));
    expect(source.questions.single, contains('verify raised server'));
  });

  test('joins several RAG documents with separators', () async {
    final source = _RecordingRagSource([
      const RagDocument(source: 'a', text: 'first'),
      const RagDocument(source: 'b', text: ' second '),
      const RagDocument(source: 'c', text: ' '),
    ]);
    final rag = InstallerRagRepository(source);

    expect(await rag.completionText(domain), 'first\n\n---\n\nsecond');
  });

  test('aboutText passes UI language code to RAG', () async {
    final source = _RecordingRagSource([
      const RagDocument(
        source: '00-about.ru.md',
        text: 'Сайт: https://solplatform.github.io/',
      ),
    ]);
    final rag = InstallerRagRepository(source);

    final text = await rag.aboutText(domain, languageCode: 'ru');

    expect(text, contains('https://solplatform.github.io/'));
    expect(source.questions.single, contains('lang=ru'));
  });

  test('uninstallDocuments asks RAG for remove commands of the step', () async {
    final source = _RecordingRagSource([
      const RagDocument(
        source: 'quickstart/uninstall/09-chat.md',
        text: '```bash\nsudo docker rm -f xmobile-flexisip-conference\n```',
      ),
    ]);
    final rag = InstallerRagRepository(source);

    final docs = await rag.uninstallDocuments(
      domain,
      InstallerStep(step: 9, title: 'Chat'),
    );

    expect(docs.single.source, 'quickstart/uninstall/09-chat.md');
    expect(source.questions.single, contains('uninstall'));
    expect(source.questions.single, contains('remove'));
    expect(source.questions.single, contains('step 9'));
  });
}
