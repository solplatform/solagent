import 'attachment_uploader.dart';

/// Заглушка загрузчика файлов для Claude.
///
/// Claude поддерживает file attachments через ContentBlock (type: image/document).
class ClaudeAttachmentUploader implements AttachmentUploader {
  @override
  Future<String> upload(List<int> bytes, String fileName, String mimeType) {
    throw UnimplementedError(
      'Claude file attachment not yet implemented. '
      'Claude supports files via ContentBlock (image/document). '
      'Add your Anthropic API key to enable.',
    );
  }
}
