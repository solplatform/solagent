import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/ssh/ssh_bootstrap_service.dart';
import 'package:sol_agent/ssh/ssh_errors.dart';

/// Запустить удалённую команду локально через sh с изолированным HOME.
Future<ProcessResult> _runCommand(String command, Directory home) {
  return Process.run(
    'sh',
    ['-c', command],
    environment: {'HOME': home.path},
  );
}

void main() {
  group('quoteShellArg', () {
    test('quotes plain value', () {
      expect(quoteShellArg('abc'), "'abc'");
    });

    test('escapes single quotes', () {
      expect(quoteShellArg("it's"), r"'it'\''s'");
    });

    test('preserves arbitrary value as single argument in sh', () async {
      const value = "a'b\"c \$HOME `id`\\d";
      final result = await Process.run(
        'sh',
        ['-c', 'printf %s ${quoteShellArg(value)}'],
      );
      expect(result.exitCode, 0);
      expect(result.stdout, value);
    });
  });

  group('buildAuthorizedKeysCommand', () {
    late Directory home;

    setUp(() async {
      home = await Directory.systemTemp.createTemp('bootstrap_test_');
    });

    tearDown(() async {
      try {
        await home.delete(recursive: true);
      } catch (_) {}
    });

    test('creates ~/.ssh (700) and authorized_keys (600) with new key', () async {
      const key = 'ssh-ed25519 AAAANewKeyBase64 solagent@linux:abc';
      final command = buildAuthorizedKeysCommand(
        publicKey: key,
        comment: 'solagent@linux:abc',
      );

      final result = await _runCommand(command, home);
      expect(result.exitCode, 0, reason: 'stderr: ${result.stderr}');

      final sshDir = Directory('${home.path}/.ssh');
      expect(sshDir.existsSync(), isTrue);
      expect(sshDir.statSync().mode & 0x1FF, 0x1C0); // 0700

      final authFile = File('${sshDir.path}/authorized_keys');
      expect(authFile.existsSync(), isTrue);
      expect(authFile.readAsStringSync(), '$key\n');
      expect(authFile.statSync().mode & 0x1FF, 0x180); // 0600
    });

    test('removes old same-device key and keeps other keys', () async {
      final sshDir = Directory('${home.path}/.ssh')..createSync(recursive: true);
      const otherKey = 'ssh-ed25519 AAAAOtherKey serj@host';
      const oldKey = 'ssh-ed25519 AAAAOldKey solagent@linux:abc';
      File('${sshDir.path}/authorized_keys')
          .writeAsStringSync('$otherKey\n$oldKey\n');

      const newKey = 'ssh-ed25519 AAAANewKey solagent@linux:abc';
      final command = buildAuthorizedKeysCommand(
        publicKey: newKey,
        comment: 'solagent@linux:abc',
      );

      final result = await _runCommand(command, home);
      expect(result.exitCode, 0, reason: 'stderr: ${result.stderr}');

      final content = File('${sshDir.path}/authorized_keys').readAsStringSync();
      expect(content, '$otherKey\n$newKey\n');
      expect(content.contains(oldKey), isFalse);
    });

    test('adds newline when existing file has no trailing newline', () async {
      final sshDir = Directory('${home.path}/.ssh')..createSync(recursive: true);
      const otherKey = 'ssh-ed25519 AAAAOtherKey serj@host';
      File('${sshDir.path}/authorized_keys').writeAsStringSync(otherKey);

      const newKey = 'ssh-ed25519 AAAANewKey solagent@linux:abc';
      final command = buildAuthorizedKeysCommand(
        publicKey: newKey,
        comment: '',
      );

      final result = await _runCommand(command, home);
      expect(result.exitCode, 0, reason: 'stderr: ${result.stderr}');

      final content = File('${sshDir.path}/authorized_keys').readAsStringSync();
      expect(content, '$otherKey\n$newKey\n');
    });

    test('is idempotent — running twice does not duplicate key', () async {
      const key = 'ssh-ed25519 AAAANewKey solagent@linux:abc';
      final command = buildAuthorizedKeysCommand(
        publicKey: key,
        comment: 'solagent@linux:abc',
      );

      final first = await _runCommand(command, home);
      expect(first.exitCode, 0, reason: 'stderr: ${first.stderr}');
      final second = await _runCommand(command, home);
      expect(second.exitCode, 0, reason: 'stderr: ${second.stderr}');

      final content =
          File('${home.path}/.ssh/authorized_keys').readAsStringSync();
      expect(content, '$key\n');
      expect(key.allMatches(content).length, 1);
    });

    test('handles comment with spaces and single quotes', () async {
      const key = "ssh-ed25519 AAAAKey solagent@pc's name";
      final command = buildAuthorizedKeysCommand(
        publicKey: key,
        comment: "solagent@pc's name",
      );

      final result = await _runCommand(command, home);
      expect(result.exitCode, 0, reason: 'stderr: ${result.stderr}');

      final content =
          File('${home.path}/.ssh/authorized_keys').readAsStringSync();
      expect(content, "$key\n");
    });
  });

  group('classifySshpassFailure', () {
    test('exit 5 -> bootstrapAuthFailed', () {
      final r = classifySshpassFailure(exitCode: 5, stdout: '', stderr: '');
      expect(r.success, isFalse);
      expect(r.errorCode, SshErrorCode.bootstrapAuthFailed);
    });

    test('Permission denied (publickey). -> bootstrapServerNoPasswordAuth', () {
      final r = classifySshpassFailure(
        exitCode: 255,
        stdout: '',
        stderr: 'serj@example.com: Permission denied (publickey).',
      );
      expect(r.errorCode, SshErrorCode.bootstrapServerNoPasswordAuth);
    });

    test('Permission denied (publickey,password). -> bootstrapAuthFailed', () {
      final r = classifySshpassFailure(
        exitCode: 255,
        stdout: '',
        stderr: 'serj@example.com: Permission denied (publickey,password).',
      );
      expect(r.errorCode, SshErrorCode.bootstrapAuthFailed);
    });

    test('Connection refused -> bootstrapFailed', () {
      final r = classifySshpassFailure(
        exitCode: 255,
        stdout: '',
        stderr: 'ssh: connect to host example.com port 22: Connection refused',
      );
      expect(r.errorCode, SshErrorCode.bootstrapFailed);
      expect(r.errorMessage, contains('Не удалось подключиться'));
    });

    test('unknown exit code -> bootstrapFailed', () {
      final r = classifySshpassFailure(exitCode: 1, stdout: '', stderr: 'boom');
      expect(r.errorCode, SshErrorCode.bootstrapFailed);
      expect(r.errorMessage, contains('exitCode=1'));
    });

    test('truncates long stderr', () {
      final r = classifySshpassFailure(
        exitCode: 1,
        stdout: '',
        stderr: 'x' * 1000,
      );
      expect(r.errorMessage!.length, lessThan(600));
    });
  });
}