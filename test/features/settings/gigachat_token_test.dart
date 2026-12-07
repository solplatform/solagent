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

    void log(String msg) {
      logFile.writeAsStringSync('$msg\n', mode: FileMode.append);
      print(msg);
    }

    final password = Platform.environment['SOLAGENT_GIGACHAT_KEY'];
    if (password == null) {
      log('ERROR: SOLAGENT_GIGACHAT_KEY env not set');
      exit(1);
    }

    log('=== GigaChat OAuth Token Test ===');
    log('Input key length: ${password.length}');
    log('Input key first 40: ${password.substring(0, 40)}');

    // Step 1: Проверяем что ключ — base64
    log('\n--- Step 1: Validate base64 ---');
    try {
      final decoded = utf8.decode(base64Decode(password.trim()));
      log('OK: decoded length: ${decoded.length}');
      log('OK: decoded first 40: ${decoded.substring(0, decoded.length > 40 ? 40 : decoded.length)}');
      log('OK: decoded contains colon: ${decoded.contains(':')}');
    } on Exception catch (e) {
      log('FAIL: Not valid base64: $e');
      exit(1);
    }

    // Step 2: OAuth запрос
    log('\n--- Step 2: OAuth request ---');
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

      log('Status: ${response.statusCode}');
      log('Data: ${response.data}');

      if (response.statusCode == 200) {
        final data = response.data as Map<String, dynamic>;
        final token = data['access_token'] as String?;
        log('Token: ${token?.substring(0, token!.length > 40 ? 40 : token.length)}...');
        log('SUCCESS: Token received');
      } else {
        log('FAIL: Status ${response.statusCode}, body: ${response.data}');
      }
    } on DioException catch (e) {
      log('DioException: ${e.message}');
      log('Status: ${e.response?.statusCode}');
      log('Data: ${e.response?.data}');
    } catch (e) {
      log('ERROR: $e');
    }

    // Step 3: Models request
    log('\n--- Step 3: Models request ---');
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

      log('Models status: ${modelsResp.statusCode}');
      log('Models data: ${modelsResp.data}');
    } on DioException catch (e) {
      log('Models DioException: ${e.message}');
      log('Status: ${e.response?.statusCode}');
      log('Data: ${e.response?.data}');
    } catch (e) {
      log('Models ERROR: $e');
    }

    log('\n=== Test complete ===');
    log('Log file: ${logFile.path}');
  });
}
