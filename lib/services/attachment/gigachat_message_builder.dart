import 'message_builder.dart';

/// Построитель сообщений для GigaChat.
///
/// Формат: {role: user, content: question, attachments: [id]}
class GigaChatMessageBuilder implements MessageBuilder {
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
        'attachments': [attachmentId],
      };
    }
    return {
      'role': 'user',
      'content': question,
    };
  }
}
