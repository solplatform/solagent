import '../../../models/domain.dart';
import '../data/installer_rag_repository.dart';
import '../models/installer_step.dart';
import '../parsing/installer_commands_extractor.dart';

/// Загружает shell-команды шага из RAG-документации (без LLM).
class InstallerStepCommandProvider {
  final InstallerRagRepository _rag;
  final InstallerCommandsExtractor _extractor;

  InstallerStepCommandProvider({
    required InstallerRagRepository rag,
    InstallerCommandsExtractor? extractor,
  })  : _rag = rag,
        _extractor = extractor ?? InstallerCommandsExtractor();

  Future<List<String>> loadCommands(Domain domain, InstallerStep step) async {
    final docs = await _rag.stepDocuments(domain, step);
    return _extractor.fromDocuments(docs);
  }

  Future<List<String>> loadUninstallCommands(
    Domain domain,
    InstallerStep step,
  ) async {
    final docs = await _rag.uninstallDocuments(domain, step);
    return _extractor.fromDocuments(docs);
  }
}
