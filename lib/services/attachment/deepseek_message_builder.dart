import 'message_builder.dart';

/// Построитель сообщений для DeepSeek.
///
/// Формат: {role: user, content: [{type: text, text: question}, {type: file, file_id: id}]}
class DeepSeekMessageBuilder implements MessageBuilder {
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
