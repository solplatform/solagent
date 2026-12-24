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

    test('loads key from extraPaths (ssh -i) and expands ~', () async {
      final generated = SshKeyGenerator.generateEd25519(comment: 'extra@local');
      final keysDir = Directory('${tempDir.path}/keys')
        ..createSync(recursive: true);
      File('${keysDir.path}/custom_key')
          .writeAsStringSync(generated.privateKeyPem);

      final pairs = await LocalSshKeysLoader.load(
        homeDir: tempDir.path,
        extraPaths: ['~/keys/custom_key'],
      );
      expect(pairs, hasLength(1));
    });

    test('ignores missing and broken extraPaths', () async {
      final sshDir = Directory('${tempDir.path}/.ssh')
        ..createSync(recursive: true);
      File('${sshDir.path}/not_a_key').writeAsStringSync('garbage');

      final pairs = await LocalSshKeysLoader.load(
        homeDir: tempDir.path,
        extraPaths: ['~/missing_key', '${sshDir.path}/not_a_key'],
      );
      expect(pairs, isEmpty);
    });
  });
}
