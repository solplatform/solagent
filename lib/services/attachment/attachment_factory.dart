import 'package:dio/dio.dart';

import '../../features/settings/settings_provider.dart';
import '../../models/llm_profile.dart';
import 'attachment_uploader.dart';
import 'claude_attachment_uploader.dart';
import 'claude_message_builder.dart';
import 'deepseek_attachment_uploader.dart';
import 'deepseek_message_builder.dart';
import 'gemini_attachment_uploader.dart';
import 'gemini_message_builder.dart';
import 'gigachat_attachment_uploader.dart';
import 'gigachat_message_builder.dart';
import 'message_builder.dart';
import 'openai_attachment_uploader.dart';
import 'openai_message_builder.dart';

/// Фабрика для создания AttachmentUploader и MessageBuilder по LLM-профилю.
class AttachmentFactory {
  final Dio _dio;
  final LlmProfile _profile;
  final String _apiKey;

  AttachmentFactory({
    required Dio dio,
    required LlmProfile llmProfile,
    required String apiKey,
  })  : _dio = dio,
        _profile = llmProfile,
        _apiKey = apiKey;

  /// Создать загрузчик файлов для текущего провайдера.
  AttachmentUploader createUploader() {
    final providerId = _profile.providerId;
    final preset = builtInPresets.firstWhere(
      (p) => p.id == providerId,
      orElse: () => builtInPresets.first,
    );
    final effectiveBaseUrl = preset.baseUrl;
    switch (providerId) {
      case 'gigachat':
        return GigaChatAttachmentUploader(
          dio: _dio,
          baseUrl: effectiveBaseUrl,
          apiKey: _apiKey,
        );
      case 'deepseek':
        return DeepSeekAttachmentUploader(
          dio: _dio,
          baseUrl: effectiveBaseUrl,
          apiKey: _apiKey,
        );
      case 'openai':
        return OpenAIAttachmentUploader();
      case 'claude':
        return ClaudeAttachmentUploader();
      case 'gemini':
        return GeminiAttachmentUploader();
      default:
        throw UnsupportedError(
          'File attachment not supported for provider "$providerId". '
          'Supported: gigachat, deepseek, openai, claude, gemini.',
        );
    }
  }

  /// Создать построитель сообщений для текущего провайдера.
  MessageBuilder createMessageBuilder() {
    final providerId = _profile.providerId;
    switch (providerId) {
      case 'gigachat':
        return GigaChatMessageBuilder();
      case 'deepseek':
        return DeepSeekMessageBuilder();
      case 'openai':
        return OpenAIMessageBuilder();
      case 'claude':
        return ClaudeMessageBuilder();
      case 'gemini':
        return GeminiMessageBuilder();
      default:
        throw UnsupportedError(
          'Message building not supported for provider "$providerId". '
          'Supported: gigachat, deepseek, openai, claude, gemini.',
        );
    }
  }
}
