import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:pinenacl/ed25519.dart';
import 'package:pointycastle/digests/sha256.dart';

/// Результат генерации SSH-ключа
class GeneratedSshKey {
  /// OpenSSH-формат приватного ключа (не логируется, не покидает устройство)
  final String privateKeyPem;

  /// Строка для ~/.ssh/authorized_keys
  final String publicKeyAuthorizedKeys;

  /// SHA256 fingerprint в формате base64
  final String fingerprint;

  const GeneratedSshKey({
    required this.privateKeyPem,
    required this.publicKeyAuthorizedKeys,
    required this.fingerprint,
  });
}

/// Генератор SSH-ключей Ed25519
///
/// Использует pinenacl для криптографической генерации пары.
/// Приватный ключ форматируется через dartssh2 (OpenSSHEd25519KeyPair.toPem)
/// — гарантирует 100% совместимость с парсером dartssh2.
/// Приватный ключ никогда не логируется и не покидает устройство.
class SshKeyGenerator {
  /// Генерировать пару Ed25519
  ///
  /// [comment] — комментарий для публичного ключа (по умолчанию "solagent@local")
  ///
  /// Возвращает [GeneratedSshKey] с:
  /// - [privateKeyPem] — OpenSSH PEM-формат приватного ключа
  /// - [publicKeyAuthorizedKeys] — строка для authorized_keys
  /// - [fingerprint] — SHA256 fingerprint
  static GeneratedSshKey generateEd25519({String comment = 'solagent@local'}) {
    // Генерируем пару Ed25519 через pinenacl
    final signingKey = SigningKey.generate();

    // Seed (32 bytes) — это приватный ключ Ed25519
    final seed = signingKey.seed.asTypedList;

    // Публичный ключ (32 bytes)
    final publicKey = signingKey.verifyKey.asTypedList;

    // Формируем приватный ключ в OpenSSH PEM через dartssh2
    // OpenSSHEd25519KeyPair принимает 64-байтный private key: seed (32) + publicKey (32)
    final privateKeyExpanded = Uint8List(64);
    privateKeyExpanded.setRange(0, 32, seed);
    privateKeyExpanded.setRange(32, 64, publicKey);

    final sshKeyPair = OpenSSHEd25519KeyPair(publicKey, privateKeyExpanded, comment);
    final privateKeyPem = sshKeyPair.toPem();

    // Формируем публичный ключ в формате authorized_keys
    final publicKeyAuthorizedKeys = _formatSshPublicKey(publicKey, comment);

    // Вычисляем SHA256 fingerprint
    final fingerprint = _computeFingerprint(publicKey);

    return GeneratedSshKey(
      privateKeyPem: privateKeyPem,
      publicKeyAuthorizedKeys: publicKeyAuthorizedKeys,
      fingerprint: fingerprint,
    );
  }

  /// Форматировать публичный ключ в SSH authorized_keys формат
  static String _formatSshPublicKey(Uint8List publicKey, String comment) {
    final typeBytes = _encodeString('ssh-ed25519');
    final keyLenBytes = _encodeLength(publicKey.length);
    final commentLenBytes = _encodeString(comment);

    final full = <Uint8List>[
      typeBytes,
      keyLenBytes,
      publicKey,
      commentLenBytes,
    ];

    final combined = Uint8List(full.fold(0, (sum, b) => sum + b.length));
    var offset = 0;
    for (final chunk in full) {
      combined.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
    }

    final b64 = base64Encode(combined);
    return 'ssh-ed25519 $b64 $comment';
  }

  /// Вычислить SHA256 fingerprint публичного ключа
  static String _computeFingerprint(Uint8List publicKey) {
    final digest = SHA256Digest();
    final hash = digest.process(publicKey);
    return base64Encode(hash);
  }

  /// Кодировать строку в SSH-формат: 4-byte length + bytes
  static Uint8List _encodeString(String str) {
    final bytes = Uint8List.fromList(str.codeUnits);
    return Uint8List.fromList([
      (bytes.length >> 24) & 0xFF,
      (bytes.length >> 16) & 0xFF,
      (bytes.length >> 8) & 0xFF,
      bytes.length & 0xFF,
      ...bytes,
    ]);
  }

  /// Кодировать длину как 4-byte big-endian
  static Uint8List _encodeLength(int length) {
    return Uint8List.fromList([
      (length >> 24) & 0xFF,
      (length >> 16) & 0xFF,
      (length >> 8) & 0xFF,
      length & 0xFF,
    ]);
  }
}
