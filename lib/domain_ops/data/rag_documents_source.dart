import '../../features/chat/backend_service.dart';

/// Один RAG-документ (чанк), полученный с бэкенда.
class RagDocument {
  final String source;
  final String text;
  final double? score;

  const RagDocument({
    required this.source,
    required this.text,
    this.score,
  });
}

/// Источник RAG-документов домена.
abstract class RagDocumentsSource {
  Future<List<RagDocument>> retrieve({
    required String domain,
    required String question,
    int k = 4,
  });
}

/// Реализация [RagDocumentsSource] через FastAPI `/api/chat` (retrieval-only).
class BackendRagDocumentsSource implements RagDocumentsSource {
  final String baseUrl;
  late final BackendService _backend = BackendService(baseUrl);

  BackendRagDocumentsSource(this.baseUrl);

  @override
  Future<List<RagDocument>> retrieve({
    required String domain,
    required String question,
    int k = 4,
  }) async {
    final result = await _backend.retrieve(
      domain: domain,
      question: question,
      k: k,
    );
    return result.chunks.map((chunk) {
      final scoreRaw = chunk['score'];
      return RagDocument(
        source: chunk['source'] as String? ?? '',
        text: chunk['text'] as String? ?? '',
        score: scoreRaw is num ? scoreRaw.toDouble() : null,
      );
    }).toList();
  }
}
