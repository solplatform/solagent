import 'package:dio/dio.dart';

import 'attachment_uploader.dart';

/// Загрузчик файлов для DeepSeek через Files API.
///
/// POST https://api.deepseek.com/files
/// purpose: text_recognition (PDF/Word/PowerPoint), user_data (txt/md/plain)
/// Возвращает file_id.
class DeepSeekAttachmentUploader implements AttachmentUploader {
  final Dio _dio;
  final String baseUrl;
  final String apiKey;

  DeepSeekAttachmentUploader({
    required Dio dio,
    required this.baseUrl,
    required this.apiKey,
  }) : _dio = dio;

  @override
  Future<String> upload(List<int> bytes, String fileName, String mimeType) async {
    final cleanBaseUrl = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;

    final url = '$cleanBaseUrl/files';

    // Определяем purpose по типу файла
    final purpose = _determinePurpose(fileName, mimeType);

    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: fileName),
      'purpose': purpose,
    });

    final response = await _dio.post(
      url,
      data: formData,
      options: Options(
        headers: {
          'Authorization': 'Bearer $apiKey',
        },
        contentType: null,
      ),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
        'DeepSeek file upload failed: HTTP ${response.statusCode} — ${response.data}',
      );
    }

    final data = response.data as Map<String, dynamic>;
    final fileId = data['id'] as String?;
    if (fileId == null || fileId.isEmpty) {
      throw Exception('DeepSeek file upload: missing "id" in response: $data');
    }
    return fileId;
  }

  /// Определить purpose по расширению/MIME-типу файла.
  String _determinePurpose(String fileName, String mimeType) {
    final ext = fileName.split('.').last.toLowerCase();
    // PDF, Word, PowerPoint — text_recognition
    if (ext == 'pdf' || ext == 'doc' || ext == 'docx' || ext == 'ppt' || ext == 'pptx') {
      return 'text_recognition';
    }
    // txt, md, plain и остальные — user_data
    return 'user_data';
  }
}
