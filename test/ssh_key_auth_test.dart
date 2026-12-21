import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

/// Тест SSH подключения с существующим ключом.
void main() async {
  // ignore: avoid_print
    print('=== SSH Key Auth Test ===\n');

  // Читаем приватный ключ
  final keyFile = File('test/keys/solagent_app_key');
  if (!keyFile.existsSync()) {
    // ignore: avoid_print
    print('ERROR: Key file not found');
    return;
  }

  final privateKeyPem = keyFile.readAsStringSync();
  // ignore: avoid_print
    print('Private key loaded, length=${privateKeyPem.length}');

  // Парсим ключ
  final keyPairs = SSHKeyPair.fromPem(privateKeyPem);
  // ignore: avoid_print
    print('Key pairs parsed: ${keyPairs.length}');

  if (keyPairs.isEmpty) {
    // ignore: avoid_print
    print('ERROR: No key pairs parsed');
    return;
  }

  final keyPair = keyPairs.first;
  // ignore: avoid_print
    print('Key type: ${keyPair.type}');
  // ignore: avoid_print
    print('Key name: ${keyPair.name}');

  // Извлекаем публичный ключ
  final pubKeyBytes = keyPair.toPublicKey().encode();
  final keyStart = 4 + keyPair.type.length + 4;
  final pubKeyData = pubKeyBytes.sublist(keyStart);
  // ignore: avoid_print
    print('Public key hex: ${pubKeyData.map((b) => b.toRadixString(16).padLeft(2, '0')).join('')}');
  // ignore: avoid_print
    print('Public key fingerprint base64: ${base64Encode(pubKeyData)}');

  // Подключаемся к серверу
  // ignore: avoid_print
    print('\n--- Подключение к серверу ---');
  try {
    final socket = await SSHSocket.connect(
      'PLACEHOLDER_PROD_SERVER',
      22,
      timeout: const Duration(seconds: 15),
    );

    final client = SSHClient(
      socket,
      username: 'server',
      identities: [...keyPairs],
      onVerifyHostKey: (type, fingerprint) async {
        // ignore: avoid_print
    print('Host key: $type fingerprint=${base64Encode(fingerprint)}');
        return true;
      },
    );

    // ignore: avoid_print
    print('Connected! Running whoami...');
    final session = await client.execute('whoami');
    final stdoutBytes = <int>[];
    await for (final data in session.stdout) {
      stdoutBytes.addAll(data);
    }
    // ignore: avoid_print
    print('Result: ${String.fromCharCodes(stdoutBytes).trim()}');

    client.close();
    // ignore: avoid_print
    print('\n=== Test PASSED ===');
  } on Exception catch (e) {
    // ignore: avoid_print
    print('ERROR: $e');
    // ignore: avoid_print
    print('\n=== Test FAILED ===');
  }
}
