import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/ssh/key_generator.dart';
import 'package:sol_agent/ssh/local_ssh_keys_loader.dart';

void main() {
  group('LocalSshKeysLoader', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('solagent_keys_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('loads private keys and ignores .pub / garbage', () async {
      final sshDir = Directory('${tempDir.path}/.ssh')
        ..createSync(recursive: true);
      final generated = SshKeyGenerator.generateEd25519(comment: 'test@local');

      File('${sshDir.path}/id_ed25519')
          .writeAsStringSync(generated.privateKeyPem);
      File('${sshDir.path}/id_ed25519.pub')
          .writeAsStringSync(generated.publicKeyAuthorizedKeys);
      File('${sshDir.path}/id_broken')
          .writeAsStringSync('-----BEGIN PRIVATE KEY-----\nbroken\n');

      final pairs = await LocalSshKeysLoader.load(homeDir: tempDir.path);
      expect(pairs, hasLength(1));
    });

    test('returns empty list when ~/.ssh is missing', () async {
      final pairs = await LocalSshKeysLoader.load(homeDir: tempDir.path);
      expect(pairs, isEmpty);
    });
  });
}
