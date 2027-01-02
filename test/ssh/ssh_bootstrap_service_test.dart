import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/ssh/ssh_bootstrap_service.dart';
import 'package:sol_agent/ssh/ssh_errors.dart';

/// Run a remote command locally via sh with isolated HOME.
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

  group('passwordRequiredMessage', () {
    // Desktop: should NOT contain "Public key" text, should mention local keys
    test('desktop suggests the password or local ~/.ssh keys', () {
      final msg = passwordRequiredMessage();
      expect(msg, contains('~/.ssh/id_*'));
      expect(msg, isNot(contains('Публичный ключ')));
    });

    // Mobile: should NOT mention local ~/.ssh keys, should mention "Public key" button
    test('mobile has no local ~/.ssh keys and points to manual public key', () {
      final msg = passwordRequiredMessage(mobile: true);
      expect(msg, contains('пароль'));
      expect(msg, contains('«Публичный ключ»'));
      expect(msg, isNot(contains('~/.ssh/id_*')));
    });
  });

  group('classifyBootstrapError', () {
    test('SSHAuthFailError -> bootstrapAuthFailed with hints', () {
      final r = classifyBootstrapError(
        SSHAuthFailError('All authentication methods failed'),
        host: 'example.com',
        port: 22,
        username: 'serj',
      );
      expect(r.success, isFalse);
      expect(r.errorCode, SshErrorCode.bootstrapAuthFailed);
      expect(r.errorMessage, contains('serj'));
      expect(r.errorMessage, contains('sudo passwd'));
      expect(r.errorMessage, contains('passwd -S'));
      expect(r.errorMessage, contains('sudo passwd -u'));
      expect(r.errorMessage, contains('keyboard-interactive'));
    });

    test('host lookup error -> bootstrapFailed with hostname hint', () {
      final r = classifyBootstrapError(
        const SocketException('Failed host lookup: example.com'),
        host: 'example.com',
        port: 22,
      );
      expect(r.errorCode, SshErrorCode.bootstrapFailed);
      expect(r.errorMessage, contains('example.com'));
      expect(r.errorMessage, contains('hostname'));
    });

    test('connection refused -> bootstrapFailed with host:port', () {
      final r = classifyBootstrapError(
        Exception('Connection refused'),
        host: 'example.com',
        port: 22,
      );
      expect(r.errorCode, SshErrorCode.bootstrapFailed);
      expect(r.errorMessage, contains('Не удалось подключиться к example.com:22'));
    });

    test('SocketException local port is stripped from message', () {
      final r = classifyBootstrapError(
        SocketException(
          'Connection timed out (OS Error: Connection timed out, errno = 110)',
          address: InternetAddress('153.51.177.106'),
          port: 45462,
        ),
        host: 'sip.solplatform.pro',
        port: 22,
      );
      expect(r.errorCode, SshErrorCode.bootstrapFailed);
      expect(r.errorMessage, contains('sip.solplatform.pro:22'));
      expect(r.errorMessage, isNot(contains('45462')));
    });

    test('SshException preserves error code', () {
      final r = classifyBootstrapError(
        const SshBootstrapException(
          code: SshErrorCode.timeout,
          rawMessage: 'authorized_keys command timeout',
        ),
        host: 'example.com',
        port: 22,
      );
      expect(r.errorCode, SshErrorCode.timeout);
      expect(r.errorMessage, contains('timeout'));
    });

    test('unknown error -> bootstrapFailed and truncates long message', () {
      final r = classifyBootstrapError(
        Exception('x' * 1000),
        host: 'example.com',
        port: 22,
      );
      expect(r.errorCode, SshErrorCode.bootstrapFailed);
      expect(r.errorMessage!.length, lessThan(600));
    });
  });
}