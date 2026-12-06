import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:dartssh2/src/ssh_message.dart';
import 'package:pinenacl/ed25519.dart';

import '../lib/ssh/key_generator.dart';

/// Тест для отладки Ed25519 подписи.
/// Проверяет: генерация -> PEM -> парсинг -> подпись -> верификация.
void main() {
  print('=== Ed25519 Debug Test ===\n');

  // 1. Генерируем ключ
  print('--- Шаг 1: Генерация ключа ---');
  final genKey = SshKeyGenerator.generateEd25519(comment: 'test');
  final pem = genKey.privateKeyPem;
  print('PEM generated, length=${pem.length} chars');
  print('PEM header: ${pem.substring(0, pem.indexOf('\n'))}');
  print('PEM footer: ${pem.substring(pem.lastIndexOf('\n') + 1)}');

  // 2. Сохраняем и восстанавливаем base64 roundtrip (как key_storage)
  print('\n--- Шаг 2: Base64 roundtrip (как key_storage) ---');
  final lines = pem
      .split('\n')
      .map((l) => l.trim())
      .where((l) =>
          l.isNotEmpty &&
          !l.startsWith('-----BEGIN') &&
          !l.startsWith('-----END'))
      .join();
  print('Base64 stripped length=${lines.length} chars');
  final decoded = base64Decode(lines);
  print('Base64 decoded length=${decoded.length} bytes');
  final reEncoded = base64Encode(decoded);
  print('Re-encoded length=${reEncoded.length} chars');
  print('Roundtrip match: ${lines == reEncoded}');

  // 3. Оборачиваем обратно в PEM
  final wrappedPem = '-----BEGIN OPENSSH PRIVATE KEY-----\n'
      '${reEncoded.replaceAllMapped(
          RegExp(r'.{1,72}'),
          (m) => '${m.group(0)}\n',
      )}'
      '-----END OPENSSH PRIVATE KEY-----';

  // 4. Парсим обратно через SSHKeyPair.fromPem
  print('\n--- Шаг 3: Парсинг PEM через SSHKeyPair.fromPem ---');
  final keyPairs = SSHKeyPair.fromPem(wrappedPem);
  print('Key pairs parsed: ${keyPairs.length}');

  if (keyPairs.isEmpty) {
    print('ERROR: No key pairs parsed!');
    return;
  }

  final keyPair = keyPairs.first;
  print('Key type: ${keyPair.type}');
  print('Key name: ${keyPair.name}');

  // 5. Проверяем длину публичного ключа
  final pubKeyBytes = keyPair.toPublicKey().encode();
  print('\n--- Шаг 4: Проверка длин ключей ---');
  print('Public key encoded length: ${pubKeyBytes.length} bytes');
  // Формат: 4-byte len + 'ssh-ed25519' (11) + 4-byte len + 32-byte key = 51
  print('Expected encoded length: 51 bytes');

  // Извлекаем 32-байтовый публичный ключ
  final reader = SSHMessageReader(pubKeyBytes);
  final type = reader.readUtf8();
  final publicKeyData = reader.readString();
  print('Public key data length: ${publicKeyData.length} bytes');
  print('Public key type string: $type');

  // 6. Подписываем и проверяем
  print('\n--- Шаг 5: Подпись и верификация ---');
  final testMsg = utf8.encode('hello world');
  print('Test message: ${String.fromCharCodes(testMsg)}');

  final signature = keyPair.sign(testMsg);
  final encodedSig = signature.encode();
  print('Signature encode() length: ${encodedSig.length} bytes');

  // Верифицируем через pinenacl напрямую
  // Для этого нужен 64-байтовый expanded key
  if (keyPair is OpenSSHEd25519KeyPair) {
    final expandedKey = keyPair.privateKey;
    print('Expanded key length: ${expandedKey.length} bytes');
    final signingKey = SigningKey.fromValidBytes(expandedKey);
    final directSig = signingKey.sign(testMsg);
    final directSigRaw = directSig.asTypedList.sublist(0, 64);
    print('Direct signature raw length: ${directSigRaw.length} bytes');

    // Верифицируем
    final verifyKey = VerifyKey(publicKeyData);
    final directVerify = verifyKey.verify(
      signature: Signature(directSigRaw),
      message: Uint8List.fromList(testMsg),
    );
    print('Direct signature verification: $directVerify');
  }

  // 7. Ключевая проверка: что внутри keyPair.privateKey после парсинга
  print('\n--- Шаг 6: Внутренняя структура keyPair ---');
  // OpenSSHEd25519KeyPair имеет поле privateKey (64 bytes)
  // Но SSHKeyPair.fromPem() возвращает абстрактный тип
  // Нужно привести к конкретному типу
  if (keyPair is OpenSSHEd25519KeyPair) {
    print('keyPair is OpenSSHEd25519KeyPair');
    print('publicKey length: ${keyPair.publicKey.length} bytes');
    print('privateKey length: ${keyPair.privateKey.length} bytes');
    print('comment: ${keyPair.comment}');

    // Проверяем что privateKey == seed || publicKey
    if (keyPair.privateKey.length == 64) {
      final seed = keyPair.privateKey.sublist(0, 32);
      final pk = keyPair.privateKey.sublist(32, 64);
      print('privateKey[0:32] (seed) == publicKey: ${seed.equals(keyPair.publicKey)}');
      print('privateKey[32:64] (pk) == publicKey: ${pk.equals(keyPair.publicKey)}');
    }

    // Пробуем подписать этим ключом
    final testMsg2 = Uint8List.fromList(utf8.encode('test signature'));
    final sig2 = keyPair.sign(testMsg2);
    print('Signed with parsed keyPair, sig.encode() length: ${sig2.encode().length}');

    // Верифицируем
    final sig2Raw = sig2.encode();
    // SSH wire format: skip type string and length prefixes
    // Actually sig2.encode() returns SSH wire format, need raw 64 bytes
    // Let me check what encode() returns for SSHEd25519Signature
    print('Signature bytes (first 20): ${sig2Raw.take(20).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
  } else {
    print('keyPair is NOT OpenSSHEd25519KeyPair, runtimeType: ${keyPair.runtimeType}');
  }

  print('\n=== Test complete ===');
}

extension on Uint8List {
  bool equals(Uint8List other) {
    if (length != other.length) return false;
    for (var i = 0; i < length; i++) {
      if (this[i] != other[i]) return false;
    }
    return true;
  }
}
