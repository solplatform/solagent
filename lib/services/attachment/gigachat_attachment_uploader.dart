import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import 'attachment_uploader.dart';

/// Загрузчик файлов для GigaChat через Files API.
///
/// POST https://api.giga.chat/v1/files
/// purpose=general
/// Возвращает file id.
class GigaChatAttachmentUploader implements AttachmentUploader {
  final Dio _dio;
  final String baseUrl;
  final String apiKey;

  GigaChatAttachmentUploader({
    required Dio dio,
    required this.baseUrl,
    required this.apiKey,
  }) : _dio = dio;

  @override
  Future<String> upload(List<int> bytes, String fileName, String mimeType) async {
    final cleanBaseUrl = baseUrl.endsWith('/chat/completions')
        ? baseUrl.substring(0, baseUrl.indexOf('/chat'))
        : baseUrl.endsWith('/v1')
            ? baseUrl
            : baseUrl.endsWith('/')
                ? baseUrl.substring(0, baseUrl.length - 1)
                : baseUrl;

    final url = '$cleanBaseUrl/files';

    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: fileName),
      'purpose': 'general',
    });

    // GigaChat требует OAuth-токен
    final token = await _getGigaChatToken();
    final response = await _dio.post(
      url,
      data: formData,
      options: Options(
        headers: {
          'Authorization': 'Bearer $token',
          'X-Client-ID': 'sol-agent-client',
        },
        contentType: null, // Dio auto-sets multipart boundary
      ),
    );

    if (response.statusCode != 200) {
      throw Exception(
        'GigaChat file upload failed: HTTP ${response.statusCode} — ${response.data}',
      );
    }

    final data = response.data as Map<String, dynamic>;
    final id = data['id'] as String?;
    if (id == null || id.isEmpty) {
      throw Exception('GigaChat file upload: missing "id" in response: $data');
    }
    return id;
  }

  /// Получить OAuth-токен GigaChat (аналогично ChatService._getGigaChatToken)
  Future<String> _getGigaChatToken() async {
    final encodedKey = base64Encode(utf8.encode(apiKey));
    final httpClient = HttpClient();
    httpClient.badCertificateCallback = (cert, host, port) => true;
    final request = await httpClient.postUrl(
      Uri.parse('https://ngw.devices.sberbank.ru:9443/api/v2/oauth'),
    );
    request.headers.set('Content-Type', 'application/x-www-form-urlencoded');
    request.headers.set('Accept', 'application/json');
    request.headers.set('Authorization', 'Basic $encodedKey');
    request.headers.set('RqUID', _generateUuid());
    request.write('scope=GIGACHAT_API_PERS');
    final response = await request.close();
    final responseBody = await response.transform(utf8.decoder).join();
    httpClient.close();

    if (response.statusCode != 200) {
      throw Exception('Failed to get GigaChat token: ${response.statusCode}');
    }

    final data = jsonDecode(responseBody) as Map<String, dynamic>;
    return data['access_token'] as String;
  }

  String _generateUuid() => const Uuid().v4();
}
