import 'package:flutter/foundation.dart';

import '../../../domain_ops/data/rag_documents_source.dart';
import '../../../features/settings/settings_provider.dart';
import '../../../models/domain.dart';
import '../data/installer_rag_repository.dart';
import '../models/installer_plan.dart';
import '../parsing/installer_plan_parser.dart';

/// Результат построения плана: сам план + справочный текст «about».
class InstallerPlanBuildResult {
  final InstallerPlan plan;
  final String aboutText;

  const InstallerPlanBuildResult({
    required this.plan,
    required this.aboutText,
  });
}

/// Строит план установки детерминированно: RAG → `00-plan.md` → парсер.
///
/// LLM для плана и команд не используется — только для fix при ошибках.
class InstallerPlanBuilder {
  final RagDocumentsSource Function(String backendUrl) _sourceFactory;
  final InstallerPlanParser _planParser;
  final String? languageCode;

  InstallerPlanBuilder({
    required RagDocumentsSource Function(String backendUrl) sourceFactory,
    InstallerPlanParser? planParser,
    this.languageCode,
  })  : _sourceFactory = sourceFactory,
        _planParser = planParser ?? InstallerPlanParser();

  Future<InstallerPlanBuildResult> build(Domain domain) async {
    final backendUrl =
        domain.backendUrl ?? SettingsNotifier.effectiveBackendUrl;
    final repository = InstallerRagRepository(_sourceFactory(backendUrl));

    var aboutText = '';
    try {
      aboutText = await repository.aboutText(
        domain,
        languageCode: languageCode,
      );
    } catch (e) {
      debugPrint('[Installer] about RAG failed: $e');
    }

    final planText = await repository.planText(domain);
    final steps = _planParser.parse(planText);
    if (steps.isEmpty) {
      throw Exception(
        'В документации домена "${domain.name}" не найден план установки (00-plan.md).',
      );
    }

    return InstallerPlanBuildResult(
      plan: InstallerPlan(
        domain: domain,
        backendUrl: backendUrl,
        steps: steps,
      ),
      aboutText: aboutText,
    );
  }
}
