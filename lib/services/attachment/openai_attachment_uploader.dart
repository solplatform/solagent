import 'attachment_uploader.dart';

/// Заглушка загрузчика файлов для OpenAI.
///
/// OpenAI Files API (https://platform.openai.com/docs/api-reference/files)
/// требует endpoint /v1/files с purpose=assistants.
class OpenAIAttachmentUploader implements AttachmentUploader {
  @override
  Future<String> upload(List<int> bytes, String fileName, String mimeType) {
    throw UnimplementedError(
      'OpenAI file attachment not yet implemented. '
      'OpenAI Files API: POST /v1/files with purpose=assistants. '
      'Add your OpenAI API key and base URL to enable.',
    );
  }
}
