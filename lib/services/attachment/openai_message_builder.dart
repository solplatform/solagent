import 'message_builder.dart';

/// Построитель сообщений для OpenAI.
///
/// OpenAI поддерживает attachments через attachments array in messages.
class OpenAIMessageBuilder implements MessageBuilder {
  @override
  Map<String, dynamic> buildUserMessage(
    String question, {
    String? attachmentId,
    String? mimeType,
  }) {
    if (attachmentId != null && attachmentId.isNotEmpty) {
      return {
        'role': 'user',
        'content': question,
        'attachments': [
          {'type': 'file', 'file_id': attachmentId},
        ],
      };
    }
    return {
      'role': 'user',
      'content': question,
    };
  }
}
