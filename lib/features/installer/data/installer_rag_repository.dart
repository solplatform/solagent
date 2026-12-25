import '../../../domain_ops/data/rag_documents_source.dart';
import '../../../models/domain.dart';
import '../models/installer_step.dart';

/// RAG-запросы, специфичные для установщика домена.
class InstallerRagRepository {
  final RagDocumentsSource _source;

  InstallerRagRepository(this._source);

  Future<String> aboutText(Domain domain, {String? languageCode}) async {
    final lang =
        (languageCode == null || languageCode.isEmpty) ? 'en' : languageCode;
    final docs = await _source.retrieve(
      domain: domain.value,
      question:
          'about overview what is ${domain.name} purpose links lang=$lang',
      k: 1,
    );
    return _joinText(docs);
  }

  Future<String> planText(Domain domain) async {
    final docs = await _source.retrieve(
      domain: domain.value,
      question: 'installation plan list of steps',
      k: 1,
    );
    return _joinText(docs);
  }

  Future<List<RagDocument>> stepDocuments(
    Domain domain,
    InstallerStep step,
  ) {
    // Docker-шаг и другие сложные шаги требуют больше документов (k=10),
    // чтобы LLM видел полную последовательность: очистка → ключ → репозиторий → установка → проверка
    final k = (step.step == 1) ? 10 : 4;
    // Используем номер шага как префикс файла (01-1-docker-all.md, 01-2-go.md)
    final stepPrefix = step.step.toString().padLeft(2, '0');
    return _source.retrieve(
      domain: domain.value,
      question: 'shell commands $stepPrefix- quickstart $step.title',
      k: k,
    );
  }

  /// Команды удаления компонентов шага (`quickstart/uninstall/NN-*.md`).
  Future<List<RagDocument>> uninstallDocuments(
    Domain domain,
    InstallerStep step,
  ) {
    return _source.retrieve(
      domain: domain.value,
      question:
          'uninstall remove commands for step ${step.step}: ${step.title}',
      k: 4,
    );
  }

  Future<String> completionText(Domain domain) async {
    final docs = await _source.retrieve(
      domain: domain.value,
      question:
          'invitation client app Android install link how to connect domain admin login',
      k: 1,
    );
    return _joinText(docs);
  }

  Future<String> verificationText(Domain domain) async {
    final docs = await _source.retrieve(
      domain: domain.value,
      question: 'verify raised server health ports logs checklist',
      k: 1,
    );
    return _joinText(docs);
  }

  String _joinText(List<RagDocument> docs) => docs
      .map((d) => d.text.trim())
      .where((t) => t.isNotEmpty)
      .join('\n\n---\n\n');
}
