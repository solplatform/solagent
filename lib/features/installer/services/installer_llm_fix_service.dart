import 'package:flutter/foundation.dart';

import '../../../data/llm_profile_store.dart';
import '../../../features/chat/chat_service.dart';
import '../../../features/settings/settings_provider.dart';
import '../../../models/domain.dart';
import '../../../models/llm_profile.dart';
import '../../../prompts/agent_prompts.dart';
import '../models/llm_fix_decision.dart';
import '../parsing/llm_fix_response_parser.dart';
import 'llm_fix_service.dart';

/// LLM-подсказка при падении команды установки.
///
/// Единственное место установщика, где используется LLM: план и команды
/// берутся детерминированно из RAG-документации.
class InstallerLlmFixService implements LlmFixService {
  final LlmProfileStore _llmStore;
  final ChatService _chatService;
  final LlmFixResponseParser _parser;

  InstallerLlmFixService({
    required LlmProfileStore llmStore,
    required ChatService chatService,
    LlmFixResponseParser? parser,
  })  : _llmStore = llmStore,
        _chatService = chatService,
        _parser = parser ?? LlmFixResponseParser();

  /// Вернуть решение LLM или `null`, если LLM-профиль/ключ недоступен.
  @override
  Future<LlmFixDecision?> suggestFix({
    required Domain domain,
    required String command,
    required int? exitCode,
    required String output,
    List<String> previousCommands = const [],
    String? stepTitle,
    String diagnostics = '',
    String ragDocuments = '',
  }) async {
    final profileId = domain.llmProfileId;
    if (profileId == null) return null;

    LlmProfile? profile;
    try {
      profile = await _llmStore.getById(profileId);
    } catch (_) {
      profile = null;
    }
    if (profile == null) return null;

    final apiKey = await _llmStore.getApiKey(profile.id);
    if (apiKey == null || apiKey.trim().isEmpty) return null;

    final preset = builtInPresets.firstWhere(
      (p) => p.id == profile!.providerId,
      orElse: () => builtInPresets.first,
    );
    final prompt = AgentPrompts.installerFixPrompt(
      command: command,
      exitCode: exitCode,
      output: output,
      previousCommands: previousCommands,
      stepTitle: stepTitle,
      diagnostics: diagnostics,
      ragDocuments: ragDocuments,
    );

    debugPrint(
        '[Installer] Asking LLM for fix: command=$command, exitCode=$exitCode');
    final response = await _chatService.sendMessage(
      messages: [
        {'role': 'system', 'content': prompt},
        {'role': 'user', 'content': 'Analyze the error and suggest a fix.'},
      ],
      apiKey: apiKey,
      model: profile.model.trim().isEmpty ? preset.defaultModel : profile.model,
      baseUrl: preset.baseUrl,
      providerId: profile.providerId,
    ).timeout(const Duration(seconds: 90));
    return _parser.parse(response.answer);
  }
}
