import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

/// Тест SSH подключения с существующим ключом.
void main() async {
  print('=== SSH Key Auth Test ===\n');

  // Читаем приватный ключ
  final keyFile = File('test/keys/solagent_app_key');
  if (!keyFile.existsSync()) {
    print('ERROR: Key file not found');
    return;
  }

  final privateKeyPem = keyFile.readAsStringSync();
  print('Private key loaded, length=${privateKeyPem.length}');

  // Парсим ключ
  final keyPairs = SSHKeyPair.fromPem(privateKeyPem);
  print('Key pairs parsed: ${keyPairs.length}');

  if (keyPairs.isEmpty) {
    print('ERROR: No key pairs parsed');
    return;
  }

  final keyPair = keyPairs.first;
  print('Key type: ${keyPair.type}');
  print('Key name: ${keyPair.name}');

  // Извлекаем публичный ключ
  final pubKeyBytes = keyPair.toPublicKey().encode();
  final keyStart = 4 + keyPair.type.length + 4;
  final pubKeyData = pubKeyBytes.sublist(keyStart);
  print('Public key hex: ${pubKeyData.map((b) => b.toRadixString(16).padLeft(2, '0')).join('')}');
  print('Public key fingerprint base64: ${base64Encode(pubKeyData)}');

  // Подключаемся к серверу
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
        print('Host key: $type fingerprint=${base64Encode(fingerprint)}');
        return true;
      },
    );

    print('Connected! Running whoami...');
    final session = await client.execute('whoami');
    final stdoutBytes = <int>[];
    await for (final data in session.stdout) {
      stdoutBytes.addAll(data);
    }
    print('Result: ${String.fromCharCodes(stdoutBytes).trim()}');

    client.close();
    print('\n=== Test PASSED ===');
  } on Exception catch (e) {
    print('ERROR: $e');
    print('\n=== Test FAILED ===');
  }
}
