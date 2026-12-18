import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:pinenacl/ed25519.dart';
import 'package:pointycastle/digests/sha256.dart';

/// Результат генерации SSH-ключа
class GeneratedSshKey {
  final String privateKeyPem;
  final String publicKeyAuthorizedKeys;
  final String fingerprint;

  const GeneratedSshKey({
    required this.privateKeyPem,
    required this.publicKeyAuthorizedKeys,
    required this.fingerprint,
  });
}

/// Генератор SSH-ключей Ed25519
///
/// [comment] — комментарий для публичного ключа (по умолчанию "solagent@local").
/// Для идентификации устройства используйте формат "solagent@\u003cdevice-id\u003e".
class SshKeyGenerator {
  static GeneratedSshKey generateEd25519({String comment = 'solagent@local'}) {
    final signingKey = SigningKey.generate();
    final seed = signingKey.seed.asTypedList;
    final publicKey = signingKey.verifyKey.asTypedList.sublist(0, 32);

    final privateKeyExpanded = Uint8List(64);
    privateKeyExpanded.setRange(0, 32, seed);
    privateKeyExpanded.setRange(32, 64, publicKey);

    final sshKeyPair = OpenSSHEd25519KeyPair(publicKey, privateKeyExpanded, comment);
    final privateKeyPem = sshKeyPair.toPem();

    final publicKeyAuthorizedKeys = _formatSshPublicKey(publicKey, comment);
    final fingerprint = _computeFingerprint(publicKey);

    return GeneratedSshKey(
      privateKeyPem: privateKeyPem,
      publicKeyAuthorizedKeys: publicKeyAuthorizedKeys,
      fingerprint: fingerprint,
    );
  }

  /// Собрать строку формата `authorized_keys` из приватного ключа в PEM.
  ///
  /// Нужно, чтобы показать/скопировать публичный ключ существующего профиля
  /// (например, чтобы вручную добавить его в `~/.ssh/authorized_keys`).
  static String publicKeyAuthorizedKeysFromPem(
    String pem, {
    String comment = 'solagent@local',
  }) {
    final pairs = SSHKeyPair.fromPem(pem);
    if (pairs.isEmpty) {
      throw const FormatException('SSHKeyPair.fromPem returned no keys');
    }
    final pair = pairs.first;
    final blob = pair.toPublicKey().encode();
    return '${pair.type} ${base64Encode(blob)} $comment';
  }

  static String _formatSshPublicKey(Uint8List publicKey, String comment) {
    final typeBytes = _encodeString('ssh-ed25519');
    final keyLenBytes = _encodeLength(publicKey.length);

    final full = <Uint8List>[typeBytes, keyLenBytes, publicKey];
    final combined = Uint8List(full.fold(0, (sum, b) => sum + b.length));
    var offset = 0;
    for (final chunk in full) {
      combined.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
    }

    return 'ssh-ed25519 ${base64Encode(combined)} $comment';
  }

  static String _computeFingerprint(Uint8List publicKey) {
    final digest = SHA256Digest();
    return base64Encode(digest.process(publicKey));
  }

  static Uint8List _encodeString(String str) {
    final bytes = str.codeUnits;
    return Uint8List.fromList([
      (bytes.length >> 24) & 0xFF,
      (bytes.length >> 16) & 0xFF,
      (bytes.length >> 8) & 0xFF,
      bytes.length & 0xFF,
      ...bytes,
    ]);
  }

  static Uint8List _encodeLength(int length) {
    return Uint8List.fromList([
      (length >> 24) & 0xFF,
      (length >> 16) & 0xFF,
      (length >> 8) & 0xFF,
      length & 0xFF,
    ]);
  }
}
