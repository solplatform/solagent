import '../../../models/domain.dart';
import '../models/llm_fix_decision.dart';

/// Интерфейс LLM-подсказки при падении install-команды.
///
/// Установщик вызывает его только при ошибке выполнения команды изменения
/// состояния — не при ошибке проверки (CheckError) и не для «починки»
/// checkCommand.
abstract class LlmFixService {
  Future<LlmFixDecision?> suggestFix({
    required Domain domain,
    required String command,
    required int? exitCode,
    required String output,
    List<String> previousCommands,
    String? stepTitle,
    String diagnostics,
    String ragDocuments,
  });
}
