import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

void main() {
  test('GigaChat OAuth token flow', () async {
    final logFile = File('/tmp/gigachat_test.log');
    logFile.writeAsStringSync('');

    void // ignore: avoid_print
    print(String msg) {
      logFile.writeAsStringSync('$msg\n', mode: FileMode.append);
      // ignore: avoid_print
    print(msg);
    }

    final password = Platform.environment['SOLAGENT_GIGACHAT_KEY'];
    if (password == null) {
      // ignore: avoid_print
    print('ERROR: SOLAGENT_GIGACHAT_KEY env not set');
      exit(1);
    }

    // ignore: avoid_print
    print('=== GigaChat OAuth Token Test ===');
    // ignore: avoid_print
    print('Input key length: ${password.length}');
    // ignore: avoid_print
    print('Input key first 40: ${password.substring(0, 40)}');

    // Step 1: Проверяем что ключ — base64
    // ignore: avoid_print
    print('\n--- Step 1: Validate base64 ---');
    try {
      final decoded = utf8.decode(base64Decode(password.trim()));
      // ignore: avoid_print
    print('OK: decoded length: ${decoded.length}');
      // ignore: avoid_print
    print('OK: decoded first 40: ${decoded.substring(0, decoded.length > 40 ? 40 : decoded.length)}');
      // ignore: avoid_print
    print('OK: decoded contains colon: ${decoded.contains(':')}');
    } on Exception catch (e) {
      // ignore: avoid_print
    print('FAIL: Not valid base64: $e');
      exit(1);
    }

    // Step 2: OAuth запрос
    // ignore: avoid_print
    print('\n--- Step 2: OAuth request ---');
    final dio = Dio();
    (dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
      final client = HttpClient();
      client.badCertificateCallback = (cert, host, port) => true;
      return client;
    };

    try {
      final response = await dio.post(
        'https://ngw.devices.sberbank.ru:9443/api/v2/oauth',
        data: 'scope=GIGACHAT_API_PERS',
        options: Options(
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
            'Authorization': 'Basic $password',
            'RqUID': const Uuid().v4(),
          },
          responseType: ResponseType.json,
        ),
      );

      // ignore: avoid_print
    print('Status: ${response.statusCode}');
      // ignore: avoid_print
    print('Data: ${response.data}');

      if (response.statusCode == 200) {
        final data = response.data as Map<String, dynamic>;
        final token = data['access_token'] as String?;
        // ignore: avoid_print
    print('Token: ${token?.substring(0, token.length > 40 ? 40 : token.length)}...');
        // ignore: avoid_print
    print('SUCCESS: Token received');
      } else {
        // ignore: avoid_print
    print('FAIL: Status ${response.statusCode}, body: ${response.data}');
      }
    } on DioException catch (e) {
      // ignore: avoid_print
    print('DioException: ${e.message}');
      // ignore: avoid_print
    print('Status: ${e.response?.statusCode}');
      // ignore: avoid_print
    print('Data: ${e.response?.data}');
    } catch (e) {
      // ignore: avoid_print
    print('ERROR: $e');
    }

    // Step 3: Models request
    // ignore: avoid_print
    print('\n--- Step 3: Models request ---');
    try {
      final tokenResp = await dio.post(
        'https://ngw.devices.sberbank.ru:9443/api/v2/oauth',
        data: 'scope=GIGACHAT_API_PERS',
        options: Options(
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
            'Authorization': 'Basic $password',
            'RqUID': const Uuid().v4(),
          },
          responseType: ResponseType.json,
        ),
      );

      final token = (tokenResp.data as Map<String, dynamic>)['access_token'] as String;

      final modelsResp = await dio.get(
        'https://api.giga.chat/v1/models',
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        ),
      );

      // ignore: avoid_print
    print('Models status: ${modelsResp.statusCode}');
      // ignore: avoid_print
    print('Models data: ${modelsResp.data}');
    } on DioException catch (e) {
      // ignore: avoid_print
    print('Models DioException: ${e.message}');
      // ignore: avoid_print
    print('Status: ${e.response?.statusCode}');
      // ignore: avoid_print
    print('Data: ${e.response?.data}');
    } catch (e) {
      // ignore: avoid_print
    print('Models ERROR: $e');
    }

    // ignore: avoid_print
    print('\n=== Test complete ===');
    // ignore: avoid_print
    print('Log file: ${logFile.path}');
  });
}
