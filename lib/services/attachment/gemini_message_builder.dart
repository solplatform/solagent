import 'message_builder.dart';

/// Построитель сообщений для Gemini.
class GeminiMessageBuilder implements MessageBuilder {
  @override
  Map<String, dynamic> buildUserMessage(
    String question, {
    String? attachmentId,
    String? mimeType,
  }) {
    if (attachmentId != null && attachmentId.isNotEmpty) {
      return {
        'role': 'user',
        'parts': [
          {'text': question},
          {'file_data': {'file_uri': attachmentId}},
        ],
      };
    }
    return {
      'role': 'user',
      'parts': [{'text': question}],
    };
  }
}
