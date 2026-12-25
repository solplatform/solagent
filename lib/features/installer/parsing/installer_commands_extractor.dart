import '../../../domain_ops/data/rag_documents_source.dart';
import '../../../domain_ops/parsing/markdown_command_extractor.dart';

/// Извлекает команды шага из RAG-чанков документации (```bash-блоки).
class InstallerCommandsExtractor {
  final MarkdownCommandExtractor _extractor;

  InstallerCommandsExtractor([MarkdownCommandExtractor? extractor])
      : _extractor = extractor ?? MarkdownCommandExtractor();

  List<String> fromDocuments(List<RagDocument> documents) {
    // RAG возвращает документы в порядке релевантности, а не порядка файлов.
    // Нужно отсортировать по номеру в имени файла (01-1-docker-all.md → 01-2-go.md),
    // чтобы команды выполнялись в правильном порядке.
    final sorted = documents.toList()
      ..sort((a, b) => _fileSortKey(a.source).compareTo(_fileSortKey(b.source)));
    return _extractor.extract(sorted.map((d) => d.text));
  }

  /// Извлекает числовой префикс из имени файла для сортировки.
  /// '01-1-docker-all.md' → '01-1-'
  /// '01-2-go.md' → '01-2-'
  /// 'quickstart/01-1-docker-all.md' → '01-1-'
  static String _fileSortKey(String source) {
    final parts = source.split('/');
    final fileName = parts.last;
    // Берём первые два числовых сегмента через дефис: '01-1-' или '01-2-'
    final match = RegExp(r'^(\d+-\d+-)').firstMatch(fileName);
    return match != null ? match.group(0)! : fileName;
  }
}
