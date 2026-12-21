import 'attachment_uploader.dart';

/// Заглушка загрузчика файлов для Gemini.
///
/// Gemini поддерживает files через the Google AI API files endpoint.
class GeminiAttachmentUploader implements AttachmentUploader {
  @override
  Future<String> upload(List<int> bytes, String fileName, String mimeType) {
    throw UnimplementedError(
      'Gemini file attachment not yet implemented. '
      'Gemini supports files via Google AI API files endpoint. '
      'Add your Google API key to enable.',
    );
  }
}
