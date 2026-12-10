import 'message_builder.dart';

/// Построитель сообщений для Claude.
///
/// Claude использует ContentBlock формат.
class ClaudeMessageBuilder implements MessageBuilder {
  @override
  Map<String, dynamic> buildUserMessage(
    String question, {
    String? attachmentId,
    String? mimeType,
  }) {
    if (attachmentId != null && attachmentId.isNotEmpty) {
      return {
        'role': 'user',
        'content': [
          {'type': 'text', 'text': question},
          {'type': 'file', 'source': attachmentId},
        ],
      };
    }
    return {
      'role': 'user',
      'content': question,
    };
  }
}
