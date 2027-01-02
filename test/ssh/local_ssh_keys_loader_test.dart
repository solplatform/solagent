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

    group('resolveHomeDir', () {
      test('Windows: USERPROFILE takes priority over HOME (Git Bash HOME in MSYS format)',
          () {
        expect(
          LocalSshKeysLoader.resolveHomeDir(
            isWindows: true,
            environment: {
              'HOME': '/c/Users/user',
              'USERPROFILE': r'C:\Users\user',
            },
          ),
          r'C:\Users\user',
        );
      });

      test('Windows: empty/missing USERPROFILE → fallback to HOME', () {
        expect(
          LocalSshKeysLoader.resolveHomeDir(
            isWindows: true,
            environment: {'USERPROFILE': '', 'HOME': r'D:\home\user'},
          ),
          r'D:\home\user',
        );
        expect(
          LocalSshKeysLoader.resolveHomeDir(
            isWindows: true,
            environment: {'HOME': r'D:\home\user'},
          ),
          r'D:\home\user',
        );
      });

      test('Linux/macOS: HOME takes priority over USERPROFILE', () {
        expect(
          LocalSshKeysLoader.resolveHomeDir(
            isWindows: false,
            environment: {
              'HOME': '/home/user',
              'USERPROFILE': r'C:\Users\user',
            },
          ),
          '/home/user',
        );
      });

      test('empty environment → null', () {
        expect(
          LocalSshKeysLoader.resolveHomeDir(
            isWindows: true,
            environment: const {},
          ),
          isNull,
        );
        expect(
          LocalSshKeysLoader.resolveHomeDir(
            isWindows: false,
            environment: const {'HOME': ''},
          ),
          isNull,
        );
      });
    });
  });
}
