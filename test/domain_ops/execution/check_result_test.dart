import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/domain_ops/execution/check_result.dart';
import 'package:sol_agent/domain_ops/execution/command_preparer.dart';
import 'package:sol_agent/domain_ops/execution/execution_context.dart';
import 'package:sol_agent/domain_ops/models/command_result.dart';

void main() {
  group('CheckResult.evaluate', () {
    test('exit 0 -> achieved', () {
      final result = CheckResult.evaluate(
        const CommandResult(stdout: 'ok\n', stderr: '', exitCode: 0),
        command: 'true',
      );
      expect(result.outcome, CheckOutcome.achieved);
      expect(result.isAchieved, isTrue);
    });

    test('silent non-zero -> notAchieved', () {
      final result = CheckResult.evaluate(
        const CommandResult(stdout: '', stderr: '', exitCode: 1),
        command: 'test -f /missing',
      );
      expect(result.outcome, CheckOutcome.notAchieved);
      expect(result.isNotAchieved, isTrue);
    });

    test('permission denied -> checkError', () {
      final result = CheckResult.evaluate(
        const CommandResult(
          stdout: '',
          stderr: 'permission denied while trying to connect to the docker API '
              'at unix:///var/run/docker.sock',
          exitCode: 1,
        ),
        command: 'sudo docker ps | grep xmobile-flexisip',
      );
      expect(result.outcome, CheckOutcome.checkError);
      expect(result.isCheckError, isTrue);
      expect(result.describe(), contains('permission denied'));
    });

    test('command not found / exit 127 -> checkError', () {
      final result = CheckResult.evaluate(
        const CommandResult(
          stdout: '',
          stderr: 'bash: docker: command not found',
          exitCode: 127,
        ),
        command: 'docker ps',
      );
      expect(result.outcome, CheckOutcome.checkError);
    });

    test('sudo password required -> checkError', () {
      final result = CheckResult.evaluate(
        const CommandResult(
          stdout: '',
          stderr: 'sudo: a password is required',
          exitCode: 1,
        ),
        command: 'sudo docker ps',
      );
      expect(result.outcome, CheckOutcome.checkError);
    });

    test('docker daemon unavailable -> checkError', () {
      final result = CheckResult.evaluate(
        const CommandResult(
          stdout: '',
          stderr: 'Cannot connect to the Docker daemon at '
              'unix:///var/run/docker.sock. Is the docker daemon running?',
          exitCode: 1,
        ),
        command: 'sudo docker ps',
      );
      expect(result.outcome, CheckOutcome.checkError);
    });

    test('runner exception -> checkError', () {
      final result = CheckResult.fromException(
        Exception('SSH timeout'),
        command: 'docker ps',
      );
      expect(result.outcome, CheckOutcome.checkError);
      expect(result.exitCode, -1);
    });
  });

  group('CommandPreparer / ExecutionContext', () {
    const preparer = CommandPreparer();

    test('adds sudo for docker when non-root', () {
      expect(
        preparer.withSudoIfNeeded(
          'docker ps | grep xmobile-flexisip',
          isRoot: false,
        ),
        'sudo docker ps | grep xmobile-flexisip',
      );
    });

    test('does not duplicate existing sudo', () {
      expect(
        preparer.withSudoIfNeeded(
          'sudo docker ps | grep xmobile-flexisip',
          isRoot: false,
        ),
        'sudo docker ps | grep xmobile-flexisip',
      );
    });

    test('does not add sudo for root', () {
      expect(
        preparer.withSudoIfNeeded('docker ps', isRoot: true),
        'docker ps',
      );
    });

    test('ExecutionContext uses the same preparation for checks', () {
      const context = ExecutionContext(isRoot: false, preparer: preparer);
      expect(
        context.prepare('docker ps | grep xmobile-flexisip'),
        'sudo docker ps | grep xmobile-flexisip',
      );
      expect(
        context.prepare('sudo docker run -d --name xmobile-flexisip img'),
        'sudo docker run -d --name xmobile-flexisip img',
      );
    });
  });
}
