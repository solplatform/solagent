import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/ssh/key_generator.dart';

void main() {
  test('publicKeyAuthorizedKeysFromPem derives valid authorized_keys line', () {
    final generated = SshKeyGenerator.generateEd25519(comment: 'a@b');
    final pub = SshKeyGenerator.publicKeyAuthorizedKeysFromPem(
      generated.privateKeyPem,
      comment: 'solagent@phone',
    );

    expect(pub, startsWith('ssh-ed25519 '));
    expect(pub, endsWith(' solagent@phone'));

    final parts = pub.split(' ');
    final blob = base64Decode(parts[1]);
    expect(String.fromCharCodes(blob.sublist(4, 4 + 11)), 'ssh-ed25519');
    expect(pub, equals(generated.publicKeyAuthorizedKeys.replaceAll('a@b', 'solagent@phone')));
  });
}
