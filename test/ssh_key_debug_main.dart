import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pinenacl/ed25519.dart';

/// Временный тест для проверки ключа в secure storage.
/// Запускается на устройстве: flutter run --target=test/ssh_key_debug_main.dart
/// НЕ ПОПАДАЕТ В GIT.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  print('=== SSH Key Debug Test ===\n');

  const storage = FlutterSecureStorage();

  // 1. Читаем все ключи из secure storage
  print('--- Шаг 1: Чтение ключей из secure storage ---');
  final raw = await storage.read(key: 'ssh_key_ids');
  print('Key IDs list: $raw');

  final ids = raw?.split(',').where((s) => s.isNotEmpty).toList() ?? [];
  print('Found ${ids.length} key(s)\n');

  for (final id in ids) {
    print('--- Ключ: $id ---');
    final storedRaw = await storage.read(key: 'ssh_private_key_$id');
    if (storedRaw == null || storedRaw.isEmpty) {
      print('EMPTY');
      continue;
    }

    print('Stored raw length: ${storedRaw.length} chars');

    // Проверяем base64 roundtrip
    try {
      final decoded = base64Decode(storedRaw);
      final reencoded = base64Encode(decoded);
      print('Base64 roundtrip: ${storedRaw == reencoded ? 'OK' : 'MISMATCH'}');
      print('Decoded length: ${decoded.length} bytes');
    } on Exception catch (e) {
      print('Base64 decode ERROR: $e');
      continue;
    }

    // Оборачиваем в PEM
    final pem = '-----BEGIN OPENSSH PRIVATE KEY-----\n'
        '${storedRaw.replaceAllMapped(
            RegExp(r'.{1,72}'),
            (m) => '${m.group(0)}\n',
        )}'
        '-----END OPENSSH PRIVATE KEY-----';

    print('PEM length: ${pem.length} chars');

    // 2. Парсим через SSHKeyPair.fromPem
    try {
      final keyPairs = SSHKeyPair.fromPem(pem);
      print('Key pairs parsed: ${keyPairs.length}');

      if (keyPairs.isEmpty) {
        print('ERROR: No key pairs parsed!');
        continue;
      }

      final kp = keyPairs.first;
      print('Key type: ${kp.type}');
      print('Key name: ${kp.name}');

      // 3. Извлекаем публичный ключ
      final pubKeyBytes = kp.toPublicKey().encode();
      final keyStart = 4 + kp.type.length + 4;
      final pubKeyData = pubKeyBytes.sublist(keyStart);

      print('Public key hex: ${pubKeyData.map((b) => b.toRadixString(16).padLeft(2, '0')).join('')}');
      print('Public key fingerprint base64: ${base64Encode(pubKeyData)}');

      // 4. Подписываем и проверяем
      final testMsg = Uint8List.fromList(utf8.encode('test'));
      final signature = kp.sign(testMsg);
      print('Signature length: ${signature.encode().length} bytes');

      if (kp.type == 'ssh-ed25519') {
        try {
          final verifyKey = VerifyKey(pubKeyData);
          final sig = Signature(signature.encode());
          final valid = verifyKey.verify(signature: sig, message: testMsg);
          print('Signature verification: $valid');
        } on Exception catch (e) {
          print('Verification error: $e');
        }
      }

      // 5. Если OpenSSHEd25519KeyPair — проверяем длину privateKey
      if (kp is OpenSSHEd25519KeyPair) {
        print('privateKey length: ${kp.privateKey.length} bytes');
        print('publicKey length: ${kp.publicKey.length} bytes');
      }
    } on Exception catch (e) {
      print('PEM parse ERROR: $e');
    }
    print('');
  }

  // 6. Сравниваем с ключом на сервере
  print('--- Сравнение с ключом на сервере ---');
  print('Ключ SolAgent на сервере:');
  print('  IIKus9/KIKlKsWbt9+Zhvlvulqdx1WuMcKXfJm0O84dQ');
  print('  hex: 2082aeb3dfca20a94ab166edf7e661be5bee96a771d56b8c70a5df266d0e0f38750');
  print('\nКлюч serj@linux-mint на сервере:');
  print('  ILEsWj8hWQ6vyVwOc+SDhTy4R9QHaUZ0coXztbHERjAE');
  print('  hex: 20b54e19e9c240a4886298e6271e83999855447f5c881897f5e1e2e0d8f3a8b7');

  print('\n=== Test complete ===');
}
