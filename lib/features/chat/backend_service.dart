import 'package:dio/dio.dart';

import '../settings/settings_provider.dart';

/// Результат retrieval-запроса к бэкенду
class RetrieveResult {
  final String domain;
  final List<Map<String, dynamic>> chunks;

  const RetrieveResult({required this.domain, required this.chunks});
}

/// Сервис для вызова SolAgent-бэкенда (retrieval)
///
/// POST /api/chat → {"domain": str, "question": str, "k": int}
/// Ответ: {"domain": str, "chunks": [{"text", "source", "score"}]}
///
/// URL определяется автоматически из SettingsNotifier.effectiveBackendUrl:
///   kDebugMode   → https://dev.solplatform.pro
///   kReleaseMode → https://api.solplatform.pro
///
/// Если передан [baseUrl] — используется он вместо глобального.
class BackendService {
  final Dio _dio;

  BackendService([String? baseUrl])
      : _dio = Dio(
          BaseOptions(
            baseUrl: baseUrl ?? SettingsNotifier.effectiveBackendUrl,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 60),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
          ),
        );

  /// Retrieve chunks из базы знаний бэкенда
  Future<RetrieveResult> retrieve({
    required String domain,
    required String question,
    int k = 8,
  }) async {
    try {
      final response = await _dio.post(
        '/api/chat',
        data: {
          'domain': domain,
          'question': question,
          'k': k,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        final chunksRaw = data['chunks'];

        List<Map<String, dynamic>> chunks;
        if (chunksRaw is List) {
          chunks = chunksRaw
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList();
        } else {
          chunks = [];
        }

        return RetrieveResult(
          domain: data['domain'] as String? ?? domain,
          chunks: chunks,
        );
      }

      throw Exception(
          'Server returned status ${response.statusCode}');
    } on DioException catch (e) {
      String message;
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
          message =
              'Backend connection timeout. Check if server is running on ${_dio.options.baseUrl}.';
          break;
        case DioExceptionType.receiveTimeout:
          message = 'Backend took too long to respond.';
          break;
        case DioExceptionType.badResponse:
          final statusCode = e.response?.statusCode;
          final detail = e.response?.data is Map
              ? (e.response?.data['detail'] ??
                  e.response?.data.toString())
              : e.response?.data?.toString();
          message =
              'Backend error ($statusCode): $detail';
          break;
        case DioExceptionType.connectionError:
          message =
              'Cannot connect to backend at ${_dio.options.baseUrl}. Is the server running?';
          break;
        case DioExceptionType.unknown:
          message =
              'Network error connecting to backend at ${_dio.options.baseUrl}.';
          break;
        default:
          message = e.message ?? 'Unknown backend error';
      }
      throw Exception(message);
    }
  }
}
