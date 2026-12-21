import '../../../domain_ops/data/rag_documents_source.dart';
import '../../../domain_ops/parsing/markdown_command_extractor.dart';

/// Извлекает команды шага из RAG-чанков документации (```bash-блоки).
class InstallerCommandsExtractor {
  final MarkdownCommandExtractor _extractor;

  InstallerCommandsExtractor([MarkdownCommandExtractor? extractor])
      : _extractor = extractor ?? MarkdownCommandExtractor();

  List<String> fromDocuments(List<RagDocument> documents) {
    return _extractor.extract(documents.map((d) => d.text));
  }
}
