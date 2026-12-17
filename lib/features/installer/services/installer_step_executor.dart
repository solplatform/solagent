import 'package:flutter/foundation.dart';

import '../../../domain_ops/execution/command_preparer.dart';
import '../../../domain_ops/execution/server_command_runner.dart';
import '../../../models/domain.dart';
import '../models/installer_notice.dart';
import '../models/installer_step.dart';
import '../models/installer_step_status.dart';
import '../models/llm_fix_decision.dart';
import 'installer_llm_fix_service.dart';
import 'installer_parameter_service.dart';
import 'installer_step_command_provider.dart';

/// Колбэки, через которые исполнитель шага сообщает о ходе выполнения.
class InstallerStepExecutionHooks {
  final void Function(InstallerStepStatus status) onStatus;
  final void Function(String logEntry) onLog;
  final void Function(String info) onFixInfo;
  final void Function(String error) onError;
  final void Function(String message, InstallerNoticeKind kind) onNotice;
  final void Function(List<String> commands) onCommandsLoaded;
  final Future<bool> Function(String command, InstallerStep step)
      confirmDangerous;

  const InstallerStepExecutionHooks({
    required this.onStatus,
    required this.onLog,
    required this.onFixInfo,
    required this.onError,
    required this.onNotice,
    required this.onCommandsLoaded,
    required this.confirmDangerous,
  });
}

enum _CommandOutcome { success, stepEnded }

/// Выполняет один шаг установки: RAG-команды → pre-check → команды →
/// LLM-fix при ошибке. Не зависит от UI и от Riverpod.
class InstallerStepExecutor {
  final ServerCommandRunner runner;
  final InstallerStepCommandProvider commandProvider;
  final InstallerParameterService parameters;
  final InstallerLlmFixService llmFixService;
  final CommandPreparer commandPreparer;

  final Map<int, Map<String, int>> _retryCounts = {};

  InstallerStepExecutor({
    required this.runner,
    required this.commandProvider,
    required this.parameters,
    required this.llmFixService,
    CommandPreparer? commandPreparer,
  }) : commandPreparer = commandPreparer ?? CommandPreparer();

  void resetRetryCounts() => _retryCounts.clear();

  Future<void> executeStep({
    required Domain domain,
    required InstallerStep step,
    required bool isRoot,
    required InstallerStepExecutionHooks hooks,
  }) async {
    var commands = step.commands;

    if (commands.isEmpty) {
      try {
        commands = await commandProvider.loadCommands(domain, step);
      } catch (e) {
        final message =
            'Не удалось получить команды шага из RAG: ${_short(e.toString())}';
        hooks.onError(message);
        hooks.onStatus(InstallerStepStatus.failed);
        hooks.onNotice(
          'Шаг ${step.step} "${step.title}": $message',
          InstallerNoticeKind.error,
        );
        return;
      }
      if (commands.isNotEmpty) {
        debugPrint(
          '[Installer] Step ${step.step} extracted ${commands.length} commands from docs',
        );
        hooks.onCommandsLoaded(commands);
      }
    }

    if (commands.isEmpty) {
      const message = 'В документации шага не найдены shell-команды (```bash).';
      debugPrint('[Installer] Step ${step.step}: $message');
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice(
        'Шаг ${step.step} "${step.title}": $message',
        InstallerNoticeKind.error,
      );
      return;
    }

    if (!await _runPrecheck(domain: domain, step: step, hooks: hooks)) {
      return;
    }

    hooks.onStatus(InstallerStepStatus.running);

    for (final rawCommand in commands) {
      final outcome = await _runCommandWithHandling(
        domain: domain,
        step: step,
        rawCommand: rawCommand,
        isRoot: isRoot,
        hooks: hooks,
      );
      if (outcome == _CommandOutcome.stepEnded) return;
    }

    hooks.onStatus(InstallerStepStatus.completed);
    hooks.onNotice(
      'Шаг ${step.step}: ${step.title} — выполнен успешно.',
      InstallerNoticeKind.success,
    );
  }

  /// Возвращает true, если шаг нужно выполнять дальше; false — шаг завершён
  /// (уже установлен / checkCommand не выполнился из-за ошибки параметра).
  Future<bool> _runPrecheck({
    required Domain domain,
    required InstallerStep step,
    required InstallerStepExecutionHooks hooks,
  }) async {
    final checkCommand = step.checkCommand;
    if (checkCommand == null || checkCommand.trim().isEmpty) return true;

    String resolvedCheck;
    try {
      resolvedCheck = await parameters.resolve(checkCommand);
    } catch (e) {
      final message = _short(e.toString());
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return false;
    }

    debugPrint('[Installer] Step ${step.step} check: command=$resolvedCheck');
    try {
      final result = await runner.run(resolvedCheck);
      final skip = result.exitCode == 0;
      debugPrint(
        '[Installer] Step ${step.step} check: exitCode=${result.exitCode}, skip=$skip',
      );
      if (skip) {
        hooks.onStatus(InstallerStepStatus.skipped);
        hooks.onNotice(
          'Шаг ${step.step}: ${step.title} — уже установлено, пропущено.',
          InstallerNoticeKind.info,
        );
        return false;
      }
    } catch (e) {
      debugPrint(
        '[Installer] Step ${step.step} check failed: $e — proceeding with commands',
      );
    }
    return true;
  }

  Future<_CommandOutcome> _runCommandWithHandling({
    required Domain domain,
    required InstallerStep step,
    required String rawCommand,
    required bool isRoot,
    required InstallerStepExecutionHooks hooks,
  }) async {
    String command;
    try {
      command = await parameters.resolve(rawCommand);
    } catch (e) {
      final message = _short(e.toString());
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return _CommandOutcome.stepEnded;
    }

    if (commandPreparer.isDangerous(command)) {
      final approved = await hooks.confirmDangerous(command, step);
      if (!approved) {
        hooks.onStatus(InstallerStepStatus.failed);
        hooks.onNotice(
          'Шаг ${step.step}: выполнение команды отменено пользователем.',
          InstallerNoticeKind.warning,
        );
        return _CommandOutcome.stepEnded;
      }
    }

    final effectiveCommand =
        commandPreparer.withSudoIfNeeded(command, isRoot: isRoot);
    try {
      final result = await runner.run(effectiveCommand);
      hooks.onLog(
        'Command: $effectiveCommand\nexitCode: ${result.exitCode}\n'
        '${result.stdout}${result.stderr}',
      );
      if (result.exitCode == 0) return _CommandOutcome.success;

      final error = 'Command failed: $command\n${result.stdout}${result.stderr}';
      hooks.onError(error);
      await _handleFailure(
        domain: domain,
        step: step,
        command: rawCommand,
        exitCode: result.exitCode,
        output: '${result.stdout}${result.stderr}',
        isRoot: isRoot,
        hooks: hooks,
      );
      return _CommandOutcome.stepEnded;
    } catch (e) {
      final error = e.toString();
      hooks.onLog('Exception: $error');
      hooks.onError(error);
      await _handleFailure(
        domain: domain,
        step: step,
        command: rawCommand,
        exitCode: -1,
        output: error,
        isRoot: isRoot,
        hooks: hooks,
      );
      return _CommandOutcome.stepEnded;
    }
  }

  Future<void> _handleFailure({
    required Domain domain,
    required InstallerStep step,
    required String command,
    required int? exitCode,
    required String output,
    required bool isRoot,
    required InstallerStepExecutionHooks hooks,
  }) async {
    final truncated = _short(output);
    debugPrint(
      '[Installer] Step failed, asking LLM for fix: command=$command, '
      'exitCode=$exitCode, output(first 200)=$truncated',
    );

    hooks.onStatus(InstallerStepStatus.fixing);

    final retryCounts = _retryCounts.putIfAbsent(step.step, () => {});
    const sameCommandLimit = 2;
    for (final entry in retryCounts.entries) {
      if (entry.value >= sameCommandLimit) {
        final message =
            'LLM fix loop: команда "${entry.key}" повторена $sameCommandLimit '
            'раз без успеха. Исправьте вручную.';
        debugPrint('[Installer] Step ${step.step} same-command limit reached');
        hooks.onFixInfo(
          'action=stop, reason=LLM fix loop (same command x$sameCommandLimit)',
        );
        hooks.onError(message);
        hooks.onStatus(InstallerStepStatus.failed);
        hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
        return;
      }
    }

    final totalRetries =
        retryCounts.values.fold<int>(0, (sum, count) => sum + count);
    if (totalRetries >= 3) {
      const message =
          'LLM fix loop: исчерпаны 3 попытки исправления. Исправьте вручную.';
      debugPrint('[Installer] Step ${step.step} total retry limit reached (3)');
      hooks.onFixInfo('action=stop, reason=3 total retries exhausted');
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return;
    }

    final previousCommands = retryCounts.entries
        .where((e) => e.value > 0)
        .map((e) => e.key)
        .toList();

    LlmFixDecision? decision;
    try {
      decision = await llmFixService.suggestFix(
        domain: domain,
        command: command,
        exitCode: exitCode,
        output: output,
        previousCommands: previousCommands,
      );
    } catch (e) {
      final message = 'LLM fix недоступен: ${_short(e.toString())}';
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return;
    }

    if (decision == null) {
      const message =
          'LLM fix недоступен (не настроен LLM-профиль или API-ключ домена).';
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return;
    }

    hooks.onFixInfo(
      'action=${decision.action.name}, command=${decision.fixedCommand}, '
      'reason=${decision.reason}',
    );
    debugPrint(
      '[Installer] LLM fix decision: action=${decision.action.name}, '
      'fixed_command=${decision.fixedCommand}, reason=${decision.reason}',
    );

    switch (decision.action) {
      case LlmFixAction.retry:
        await _runRetryDecision(
          domain: domain,
          step: step,
          decision: decision,
          retryCounts: retryCounts,
          isRoot: isRoot,
          hooks: hooks,
        );
        return;
      case LlmFixAction.skip:
        hooks.onStatus(InstallerStepStatus.skipped);
        hooks.onFixInfo('action=skip, reason=${decision.reason}');
        hooks.onNotice(
          'Шаг ${step.step}: пропущено — ${decision.reason}',
          InstallerNoticeKind.warning,
        );
        return;
      case LlmFixAction.stop:
        hooks.onStatus(InstallerStepStatus.failed);
        hooks.onFixInfo('action=stop, reason=${decision.reason}');
        hooks.onNotice(
          'Шаг ${step.step}: остановлено — ${decision.reason}',
          InstallerNoticeKind.error,
        );
        return;
      case LlmFixAction.unknown:
        hooks.onStatus(InstallerStepStatus.failed);
        hooks.onNotice(
          'LLM вернул неизвестное действие: ${decision.action.name}',
          InstallerNoticeKind.error,
        );
        return;
    }
  }

  Future<void> _runRetryDecision({
    required Domain domain,
    required InstallerStep step,
    required LlmFixDecision decision,
    required Map<String, int> retryCounts,
    required bool isRoot,
    required InstallerStepExecutionHooks hooks,
  }) async {
    if (decision.fixedCommand.isEmpty) {
      hooks.onStatus(InstallerStepStatus.skipped);
      hooks.onFixInfo(
        'action=retry, reason=${decision.reason} (no fixed command)',
      );
      hooks.onNotice(
        'Шаг ${step.step}: ${decision.reason} (пропущено, команда не предложена)',
        InstallerNoticeKind.warning,
      );
      return;
    }

    final isNewCommand = !retryCounts.containsKey(decision.fixedCommand) ||
        retryCounts[decision.fixedCommand] == 0;
    if (isNewCommand) {
      for (final key in retryCounts.keys) {
        retryCounts[key] = 0;
      }
      debugPrint('[Installer] Step ${step.step} LLM proposed NEW command');
    }
    retryCounts[decision.fixedCommand] =
        (retryCounts[decision.fixedCommand] ?? 0) + 1;

    String resolvedFixed;
    try {
      resolvedFixed = await parameters.resolve(decision.fixedCommand);
    } catch (e) {
      final message = _short(e.toString());
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return;
    }

    hooks.onNotice(
      'Шаг ${step.step}: LLM предлагает исправить команду:\n$resolvedFixed',
      InstallerNoticeKind.info,
    );
    hooks.onStatus(InstallerStepStatus.fixing);

    final effective =
        commandPreparer.withSudoIfNeeded(resolvedFixed, isRoot: isRoot);
    try {
      final result = await runner.run(effective);
      hooks.onLog(
        'LLM retry: $effective\nexitCode: ${result.exitCode}\n'
        '${result.stdout}${result.stderr}',
      );
      if (result.exitCode == 0) {
        hooks.onStatus(InstallerStepStatus.retried);
        hooks.onFixInfo(
          'action=retry, fixed_command=${decision.fixedCommand}, '
          'reason=${decision.reason}',
        );
        hooks.onNotice(
          'Шаг ${step.step}: ${step.title} — исправлено LLM: $effective',
          InstallerNoticeKind.success,
        );
        return;
      }

      final error = 'Retry failed: $effective\n${result.stdout}${result.stderr}';
      hooks.onError(error);
      await _handleFailure(
        domain: domain,
        step: step,
        command: decision.fixedCommand,
        exitCode: result.exitCode,
        output: '${result.stdout}${result.stderr}',
        isRoot: isRoot,
        hooks: hooks,
      );
    } catch (e) {
      final error = 'Retry exception: $e';
      hooks.onLog(error);
      hooks.onError(error);
      hooks.onFixInfo('action=retry, exception=$e');
      await _handleFailure(
        domain: domain,
        step: step,
        command: decision.fixedCommand,
        exitCode: -1,
        output: error,
        isRoot: isRoot,
        hooks: hooks,
      );
    }
  }

  String _short(String text) =>
      text.length > 200 ? '${text.substring(0, 200)}...' : text;
}
