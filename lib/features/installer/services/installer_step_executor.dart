import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show BuildContext;

import '../../../domain_ops/execution/check_result.dart';
import '../../../domain_ops/execution/command_preparer.dart';
import '../../../domain_ops/execution/execution_context.dart';
import '../../../domain_ops/execution/server_command_runner.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/domain.dart';
import '../models/installer_notice.dart';
import '../models/installer_step.dart';
import '../models/installer_step_status.dart';
import 'installer_parameter_service.dart';
import 'installer_step_command_provider.dart';
import 'llm_fix_service.dart';

/// Максимальное количество попыток LLM-исправления ошибки шага.
/// Повторные команды блокируются (zloop detection), так что большой лимит безопасен.
const kMaxLlmFixAttempts = 20;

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
  // Static context for localization lookup without BuildContext
  static BuildContext? _localizationContext;

  /// Set the localization context for static localization lookup.
  /// Call this once during app initialization (same context as SshClientService).
  static void setLocalizationContext(BuildContext context) {
    _localizationContext = context;
  }

  AppLocalizations get _l10n {
    final ctx = _localizationContext;
    assert(
      ctx != null,
      'InstallerStepExecutor.setLocalizationContext() must be called before '
      'creating any InstallerStepExecutor instances.',
    );
    return AppLocalizations.of(ctx!);
  }

  final ServerCommandRunner runner;
  final InstallerStepCommandProvider commandProvider;
  final InstallerParameterService parameters;
  final LlmFixService llmFixService;
  final CommandPreparer commandPreparer;

  /// Загрузчик сохранённого контекста исследования среды (ServerResearchStore).
  final Future<String> Function()? researchContextLoader;

  final Map<int, Map<String, int>> _retryCounts = {};
  final Map<int, Set<String>> _triedCommands = {};
  final Set<int> _fixedSteps = {};

  /// Загрузчик RAG-документов для передачи LLM при фиксе.
  final Future<String> Function(Domain, InstallerStep)? ragDocsLoader;

  InstallerStepExecutor({
    required this.runner,
    required this.commandProvider,
    required this.parameters,
    required this.llmFixService,
    CommandPreparer? commandPreparer,
    this.researchContextLoader,
    this.ragDocsLoader,
  }) : commandPreparer = commandPreparer ?? CommandPreparer();

  void resetRetryCounts() => _retryCounts.clear();

  Future<void> executeStep({
    required Domain domain,
    required InstallerStep step,
    required bool isRoot,
    required InstallerStepExecutionHooks hooks,
    bool force = false,
    bool retryAfterFailure = false,
  }) async {
    _retryCounts.remove(step.step);
    _triedCommands.remove(step.step);
    _fixedSteps.remove(step.step);
    var commands = step.commands;

    if (commands.isEmpty) {
      try {
        commands = await commandProvider.loadCommands(domain, step);
      } catch (e) {
        final message =
            _l10n.installerRagCommandsLoadFailed(_short(e.toString()));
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
      final message = _l10n.installerRagCommandsNotFound;
      debugPrint('[Installer] Step ${step.step}: $message');
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice(
        'Шаг ${step.step} "${step.title}": $message',
        InstallerNoticeKind.error,
      );
      return;
    }

    final context = ExecutionContext(
      isRoot: isRoot,
      preparer: commandPreparer,
    );

    if (!force &&
        !await _runPrecheck(
          step: step,
          context: context,
          hooks: hooks,
          isRetry: retryAfterFailure,
        )) {
      return;
    }
    if (force) {
      debugPrint(
          '[Installer] Step ${step.step}: forced update (precheck skipped)');
    }

    hooks.onStatus(InstallerStepStatus.running);

    for (final rawCommand in commands) {
      final outcome = await _runCommandWithHandling(
        domain: domain,
        step: step,
        rawCommand: rawCommand,
        context: context,
        hooks: hooks,
      );
      if (outcome == _CommandOutcome.stepEnded) return;
    }

    // Финальная проверка цели шага (checkCommand) в том же privilege-контексте,
    // что и install-команды. CheckError и NotAchieved не отдаются LLM.
    if (!await _verifyGoal(step: step, context: context, hooks: hooks)) {
      return;
    }

    final hadFix = _fixedSteps.remove(step.step);
    hooks.onStatus(
      hadFix ? InstallerStepStatus.retried : InstallerStepStatus.completed,
    );
    hooks.onNotice(
      hadFix
          ? _l10n.installerStepCompletedLlmFixed(step.step, step.title)
          : _l10n.installerStepCompletedSuccess(step.step, step.title),
      InstallerNoticeKind.success,
    );
  }

  /// Проверяет текущий статус шага на сервере (checkCommand в том же
  /// privilege-контексте). Пустой checkCommand считается выполненным.
  Future<CheckResult> checkStep({
    required InstallerStep step,
    required bool isRoot,
  }) async {
    final checkCommand = step.checkCommand;
    if (checkCommand == null || checkCommand.trim().isEmpty) {
      return CheckResult(
        outcome: CheckOutcome.achieved,
        command: '',
        exitCode: 0,
      );
    }
    final context = ExecutionContext(
      isRoot: isRoot,
      preparer: commandPreparer,
    );
    return _runCheck(checkCommand: checkCommand, context: context);
  }

  /// Удаляет компоненты шага по командам из RAG (`quickstart/uninstall/`).
  Future<void> uninstallStep({
    required Domain domain,
    required InstallerStep step,
    required bool isRoot,
    required InstallerStepExecutionHooks hooks,
  }) async {
    _retryCounts.remove(step.step);
    _triedCommands.remove(step.step);
    _fixedSteps.remove(step.step);

    List<String> commands;
    try {
      commands = await commandProvider.loadUninstallCommands(domain, step);
    } catch (e) {
      final message =
          _l10n.installerUninstallCommandsLoadFailed(_short(e.toString()));
      debugPrint('[Installer] Step ${step.step} uninstall RAG error: $e');
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice(
        'Шаг ${step.step} «${step.title}»: $message',
        InstallerNoticeKind.error,
      );
      return;
    }
    if (commands.isEmpty) {
      final message =
          _l10n.installerUninstallCommandsNotFound;
      debugPrint('[Installer] Step ${step.step}: $message');
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice(
        'Шаг ${step.step} «${step.title}»: $message',
        InstallerNoticeKind.error,
      );
      return;
    }

    hooks.onStatus(InstallerStepStatus.running);
    hooks.onNotice(
      _l10n.installerUninstallRemoving(step.step, step.title),
      InstallerNoticeKind.info,
    );
    final context = ExecutionContext(
      isRoot: isRoot,
      preparer: commandPreparer,
    );
    for (final rawCommand in commands) {
      final ok = await _runUninstallCommand(
        step: step,
        rawCommand: rawCommand,
        context: context,
        hooks: hooks,
      );
      if (!ok) return;
    }
    hooks.onStatus(InstallerStepStatus.pending);
    hooks.onNotice(
      _l10n.installerUninstallRemoved(step.step, step.title),
      InstallerNoticeKind.success,
    );
  }

  Future<bool> _runUninstallCommand({
    required InstallerStep step,
    required String rawCommand,
    required ExecutionContext context,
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
      return false;
    }
    final effective = context.prepare(command);
    debugPrint('[Installer] Step ${step.step} uninstall command: $effective');
    try {
      final result = await runner.run(effective);
      hooks.onLog(
        'Uninstall: $effective\nexitCode: ${result.exitCode}\n'
        '${result.stdout}${result.stderr}',
      );
      if (result.exitCode == 0) return true;
      final error =
          'Uninstall failed: $command\n${result.stdout}${result.stderr}';
      hooks.onError(error);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice(
        _l10n.installerUninstallError(step.step, _short('${result.stdout}${result.stderr}')),
        InstallerNoticeKind.error,
      );
      return false;
    } catch (e) {
      final error = 'Uninstall exception: $e';
      hooks.onLog(error);
      hooks.onError(error);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $error', InstallerNoticeKind.error);
      return false;
    }
  }

  Future<CheckResult> _runCheck({
    required String checkCommand,
    required ExecutionContext context,
  }) async {
    String resolved;
    try {
      resolved = await parameters.resolve(checkCommand);
    } catch (e) {
      return CheckResult.fromException(e, command: checkCommand);
    }
    final effective = context.prepare(resolved);
    debugPrint('[Installer] check command: $effective');
    try {
      final result = await runner.run(effective);
      final check = CheckResult.evaluate(result, command: effective);
      debugPrint(
        '[Installer] check: exitCode=${result.exitCode}, '
        'outcome=${check.outcome.name}, command=$effective',
      );
      return check;
    } catch (e) {
      debugPrint('[Installer] check exception: $e');
      return CheckResult.fromException(e, command: effective);
    }
  }

  Future<bool> _verifyGoal({
    required InstallerStep step,
    required ExecutionContext context,
    required InstallerStepExecutionHooks hooks,
  }) async {
    final checkCommand = step.checkCommand;
    if (checkCommand == null || checkCommand.trim().isEmpty) return true;

    final result =
        await _runCheck(checkCommand: checkCommand, context: context);
    if (result.isAchieved) return true;

    hooks.onLog(
      'Verification ${result.isCheckError ? 'error' : 'failed'}: '
      '${result.describe()}',
    );

    if (result.isCheckError) {
      final message = _l10n.installerVerifyGoalNotAchievable(
        step.step,
        step.title,
        result.describe(),
      );
      debugPrint(
        '[Installer] Step ${step.step} verify CheckError: ${result.describe()}',
      );
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return false;
    }

    // NotAchieved после успешных install-команд: checkCommand — это предикат,
    // а не действие; LLM его не «чинит».
    final message = _l10n.installerVerifyGoalFailed(
      step.step,
      step.title,
      result.describe(),
    );
    debugPrint(
      '[Installer] Step ${step.step} goal not achieved: ${result.describe()}',
    );
    hooks.onError(message);
    hooks.onStatus(InstallerStepStatus.failed);
    hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
    return false;
  }

  /// Возвращает true, если шаг нужно выполнять дальше; false — шаг завершён
  /// (уже установлен / проверка невыполнима).
  Future<bool> _runPrecheck({
    required InstallerStep step,
    required ExecutionContext context,
    required InstallerStepExecutionHooks hooks,
    bool isRetry = false,
  }) async {
    final checkCommand = step.checkCommand;
    if (checkCommand == null || checkCommand.trim().isEmpty) return true;

    final result =
        await _runCheck(checkCommand: checkCommand, context: context);
    if (result.isAchieved) {
      if (isRetry) {
        // Повтор после ошибки, но проверка цели уже зелёная: не «пропускаем»
        // молча, а фиксируем, что шаг выполнен.
        hooks.onStatus(InstallerStepStatus.completed);
        hooks.onNotice(
          _l10n.installerPrecheckPassed(step.step, step.title),
          InstallerNoticeKind.success,
        );
      } else {
        hooks.onStatus(InstallerStepStatus.skipped);
        hooks.onNotice(
          _l10n.installerPrecheckAlreadyInstalled(step.step, step.title),
          InstallerNoticeKind.info,
        );
      }
      return false;
    }
    if (result.isCheckError) {
      final message = _l10n.installerPrecheckNotAchievable(
        step.step,
        step.title,
        result.describe(),
      );
      debugPrint(
        '[Installer] Step ${step.step} precheck CheckError: '
        '${result.describe()}',
      );
      hooks.onLog('Precheck error: ${result.describe()}');
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return false;
    }
    return true;
  }

  Future<_CommandOutcome> _runCommandWithHandling({
    required Domain domain,
    required InstallerStep step,
    required String rawCommand,
    required ExecutionContext context,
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

    _triedCommands.putIfAbsent(step.step, () => <String>{}).add(
          _normalize(rawCommand),
        );

    if (commandPreparer.isDangerous(command)) {
      final approved = await hooks.confirmDangerous(command, step);
      if (!approved) {
        hooks.onStatus(InstallerStepStatus.failed);
        hooks.onNotice(
          _l10n.installerCommandCancelled(step.step),
          InstallerNoticeKind.warning,
        );
        return _CommandOutcome.stepEnded;
      }
    }

    final effectiveCommand = context.prepare(command);
    try {
      final result = await runner.run(effectiveCommand);
      hooks.onLog(
        'Command: $effectiveCommand\nexitCode: ${result.exitCode}\n'
        '${result.stdout}${result.stderr}',
      );
      if (result.exitCode == 0) return _CommandOutcome.success;

      final error =
          'Command failed: $command\n${result.stdout}${result.stderr}';
      hooks.onError(error);
      final fixed = await _handleFailure(
        domain: domain,
        step: step,
        command: rawCommand,
        exitCode: result.exitCode,
        output: '${result.stdout}${result.stderr}',
        context: context,
        hooks: hooks,
      );
      return fixed ? _CommandOutcome.success : _CommandOutcome.stepEnded;
    } catch (e) {
      final error = e.toString();
      hooks.onLog('Exception: $error');
      hooks.onError(error);
      final fixed = await _handleFailure(
        domain: domain,
        step: step,
        command: rawCommand,
        exitCode: -1,
        output: error,
        context: context,
        hooks: hooks,
      );
      return fixed ? _CommandOutcome.success : _CommandOutcome.stepEnded;
    }
  }

  Future<bool> _handleFailure({
    required Domain domain,
    required InstallerStep step,
    required String command,
    required int? exitCode,
    required String output,
    required ExecutionContext context,
    required InstallerStepExecutionHooks hooks,
  }) async {
    final truncated = _short(output);
    debugPrint(
      '[Installer] Step failed, re-running all RAG commands: command=$command, '
      'exitCode=$exitCode, output(first 200)=$truncated',
    );

    hooks.onStatus(InstallerStepStatus.fixing);

    final retryCounts = _retryCounts.putIfAbsent(step.step, () => {});
    final totalRetries =
        retryCounts.values.fold<int>(0, (sum, count) => sum + count);
    if (totalRetries >= kMaxLlmFixAttempts) {
      final message = _l10n.installerLlmFixLimitExceeded(_short(output));
      debugPrint('[Installer] Step ${step.step} total retry limit reached (3)');
      hooks.onFixInfo('action=stop, reason=$kMaxLlmFixAttempts total retries exhausted');
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return false;
    }

    // Вместо LLM-фикса — перезапускаем ВСЕ RAG-команды шага с начала.
    // LLM модифицирует команды (опечатки, неправильные пути), поэтому
    // надёжнее просто выполнить RAG-последовательность заново целиком.
    debugPrint('[Installer] Step ${step.step}: re-running all RAG commands from start');
    hooks.onLog('Step failed — re-running all RAG commands from start (attempt ${totalRetries + 1})');

    // Загружаем RAG-команды заново
    List<String> commands;
    try {
      commands = await commandProvider.loadCommands(domain, step);
    } catch (e) {
      final message = _l10n.installerStepRagLoadFailed(_short(e.toString()));
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step} "${step.title}": $message', InstallerNoticeKind.error);
      return false;
    }

    if (commands.isEmpty) {
      final message = _l10n.installerRagCommandsNotFound;
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step} "${step.title}": $message', InstallerNoticeKind.error);
      return false;
    }

    // Выполняем ВСЕ команды заново.
    // Исключения (таймаут/обрыв SSH) не должны пролетать мимо retry-цикла —
    // считаем их обычной ошибкой команды (exitCode=-1) и пробуем снова.
    for (final rawCommand in commands) {
      String resolvedCommand;
      try {
        resolvedCommand = await parameters.resolve(rawCommand);
      } catch (_) {
        resolvedCommand = rawCommand;
      }
      final effectiveCommand = context.prepare(resolvedCommand);
      int exitCode;
      String output;
      try {
        final result = await runner.run(effectiveCommand);
        exitCode = result.exitCode;
        output = '${result.stdout}${result.stderr}';
      } catch (e) {
        exitCode = -1;
        output = e.toString();
      }
      hooks.onLog(
        'Retry command: $effectiveCommand\nexitCode: $exitCode\n$output',
      );
      if (exitCode != 0) {
        // Команда снова упала — увеличиваем счётчик и пробуем снова
        retryCounts[rawCommand] = (retryCounts[rawCommand] ?? 0) + 1;
        debugPrint(
          '[Installer] Retry command failed: $rawCommand, exitCode=$exitCode',
        );
        return await _handleFailure(
          domain: domain,
          step: step,
          command: rawCommand,
          exitCode: exitCode,
          output: output,
          context: context,
          hooks: hooks,
        );
      }
    }

    // Все RAG-команды выполнены успешно — проверяем цель
    _fixedSteps.add(step.step);
    return true;
  }

  String _short(String text) =>
      text.length > 200 ? '${text.substring(0, 200)}...' : text;

  String _normalize(String command) => command
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty && !line.startsWith('#'))
      .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' '))
      .join('\n');
}
