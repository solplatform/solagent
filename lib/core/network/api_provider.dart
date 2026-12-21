import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 90),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  );

  // Отключаем проверку SSL только для доменов Сбера / GigaChat
  (dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
    final client = HttpClient();

    client.badCertificateCallback = (X509Certificate cert, String host, int port) {
      const allowedHosts = [
        'api.giga.chat',
        'gigachat.devices.sberbank.ru',
        'ngw.devices.sberbank.ru',
        'developers.sber.ru',
        'giga.chat',
      ];

      // Разрешаем только перечисленные домены
      return allowedHosts.any((allowed) => host.contains(allowed));
    };

    return client;
  };

  return dio;
});
