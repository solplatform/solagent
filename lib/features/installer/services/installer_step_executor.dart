import 'package:flutter/foundation.dart';

import '../../../domain_ops/data/rag_documents_source.dart';
import '../../../domain_ops/execution/check_result.dart';
import '../../../domain_ops/execution/command_preparer.dart';
import '../../../domain_ops/execution/execution_context.dart';
import '../../../domain_ops/execution/failure_diagnostics.dart';
import '../../../domain_ops/execution/server_command_runner.dart';
import '../../../models/domain.dart';
import '../data/installer_rag_repository.dart';
import '../models/installer_notice.dart';
import '../models/installer_step.dart';
import '../models/installer_step_status.dart';
import '../models/llm_fix_decision.dart';
import 'installer_parameter_service.dart';
import 'installer_step_command_provider.dart';
import 'llm_fix_service.dart';

/// Максимальное количество попыток LLM-исправления ошибки шага.
const kMaxLlmFixAttempts = 10;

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

    final context = ExecutionContext(
      isRoot: isRoot,
      preparer: commandPreparer,
    );

    if (!force &&
        !await _runPrecheck(step: step, context: context, hooks: hooks)) {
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
          ? 'Шаг ${step.step}: ${step.title} — выполнен успешно (исправлено LLM).'
          : 'Шаг ${step.step}: ${step.title} — выполнен успешно.',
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
          'Не удалось получить команды удаления шага из RAG: ${_short(e.toString())}';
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
      const message =
          'В документации шага не найдены команды удаления (quickstart/uninstall).';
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
      'Шаг ${step.step}: ${step.title} — удаление…',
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
      'Шаг ${step.step}: ${step.title} — удалён.',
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
        'Шаг ${step.step}: ошибка удаления — '
        '${_short('${result.stdout}${result.stderr}')}',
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
      final message = 'Шаг ${step.step} «${step.title}»: проверка цели '
          'невыполнима — ${result.describe()}. Установка не запускалась, '
          'LLM не вызывался.';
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
    final message = 'Шаг ${step.step} «${step.title}»: команды выполнены, '
        'но проверка цели не прошла — ${result.describe()}.';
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
  }) async {
    final checkCommand = step.checkCommand;
    if (checkCommand == null || checkCommand.trim().isEmpty) return true;

    final result =
        await _runCheck(checkCommand: checkCommand, context: context);
    if (result.isAchieved) {
      hooks.onStatus(InstallerStepStatus.skipped);
      hooks.onNotice(
        'Шаг ${step.step}: ${step.title} — уже установлено, пропущено.',
        InstallerNoticeKind.info,
      );
      return false;
    }
    if (result.isCheckError) {
      final message =
          'Шаг ${step.step} «${step.title}»: проверка невыполнима — '
          '${result.describe()}. Установка не запускалась, LLM не вызывался.';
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
          'Шаг ${step.step}: выполнение команды отменено пользователем.',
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
      '[Installer] Step failed, asking LLM for fix: command=$command, '
      'exitCode=$exitCode, output(first 200)=$truncated',
    );

    hooks.onStatus(InstallerStepStatus.fixing);

    final retryCounts = _retryCounts.putIfAbsent(step.step, () => {});
    final totalRetries =
        retryCounts.values.fold<int>(0, (sum, count) => sum + count);
    if (totalRetries >= kMaxLlmFixAttempts) {
      final message = 'LLM fix: исчерпан лимит $kMaxLlmFixAttempts попыток исправления. '
          'Последняя ошибка: ${_short(output)}. '
          'Исправьте вручную или нажмите «Повтор».';
      debugPrint('[Installer] Step ${step.step} total retry limit reached (3)');
      hooks.onFixInfo('action=stop, reason=$kMaxLlmFixAttempts total retries exhausted');
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return false;
    }

    // Диагностика окружения (кто мы, sudo, права на пути из команды) +
    // сохранённый результат исследования среды (ServerResearchStore) +
    // RAG-документы шага — чтобы LLM видел инструкцию, а не только ошибку.
    final baseDiagnostics = await FailureDiagnostics(runner).collect(
      command: command,
      output: output,
    );
    var diagnostics = baseDiagnostics;
    if (researchContextLoader != null) {
      try {
        final stored = (await researchContextLoader!()).trim();
        if (stored.isNotEmpty) {
          diagnostics = '$baseDiagnostics\n\n$stored';
        }
      } catch (e) {
        debugPrint('[Installer] research context load failed: $e');
      }
    }
    // Добавляем RAG-документы шага — LLM должен видеть инструкцию, а не только ошибку
    if (ragDocsLoader != null) {
      try {
        final ragDocs = await ragDocsLoader!(domain, step);
        if (ragDocs.isNotEmpty) {
          diagnostics = '$diagnostics\n\n<RAG_DOCUMENTS>\n$ragDocs\n</RAG_DOCUMENTS>';
        }
      } catch (e) {
        debugPrint('[Installer] RAG docs load failed: $e');
      }
    }
    if (diagnostics.length > 16000) {
      diagnostics = '${diagnostics.substring(0, 16000)}\n... [truncated]';
    }
    debugPrint('[Installer] diagnostics:\n$diagnostics');
    if (diagnostics.isNotEmpty) {
      hooks.onLog('Diagnostics:\n$diagnostics');
    }

    final previousCommands = <String>{
      command,
      ...retryCounts.keys,
    }.toList(growable: false);

    LlmFixDecision? decision;
    try {
      decision = await llmFixService.suggestFix(
        domain: domain,
        command: command,
        exitCode: exitCode,
        output: output,
        previousCommands: previousCommands,
        stepTitle: step.title,
        diagnostics: diagnostics,
        ragDocuments: diagnostics.contains('<RAG_DOCUMENTS>')
            ? diagnostics.split('<RAG_DOCUMENTS>')[1].split('</RAG_DOCUMENTS>')[1].trim()
            : '',
      );
    } catch (e) {
      final message = 'LLM fix недоступен: ${_short(e.toString())}. '
          'Последняя ошибка: ${_short(output)}';
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return false;
    }

    if (decision == null) {
      final message =
          'LLM fix недоступен (не настроен LLM-профиль или API-ключ домена). '
          'Последняя ошибка: ${_short(output)}';
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return false;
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
        return _runRetryDecision(
          domain: domain,
          step: step,
          decision: decision,
          retryCounts: retryCounts,
          context: context,
          hooks: hooks,
          lastError: output,
        );
      case LlmFixAction.skip:
        hooks.onStatus(InstallerStepStatus.skipped);
        hooks.onFixInfo('action=skip, reason=${decision.reason}');
        hooks.onNotice(
          'Шаг ${step.step}: пропущено — ${decision.reason}',
          InstallerNoticeKind.warning,
        );
        return false;
      case LlmFixAction.stop:
        final message = 'Шаг остановлен LLM: ${decision.reason}\n'
            'Последняя ошибка: ${_short(output)}';
        hooks.onStatus(InstallerStepStatus.failed);
        hooks.onFixInfo('action=stop, reason=${decision.reason}');
        hooks.onError(message);
        hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
        return false;
      case LlmFixAction.unknown:
        hooks.onStatus(InstallerStepStatus.failed);
        hooks.onNotice(
          'LLM вернул неизвестное действие: ${decision.action.name}',
          InstallerNoticeKind.error,
        );
        return false;
    }
  }

  Future<bool> _runRetryDecision({
    required Domain domain,
    required InstallerStep step,
    required LlmFixDecision decision,
    required Map<String, int> retryCounts,
    required ExecutionContext context,
    required InstallerStepExecutionHooks hooks,
    required String lastError,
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
      return false;
    }

    final fixedNormalized = _normalize(decision.fixedCommand);
    final tried = _triedCommands.putIfAbsent(step.step, () => <String>{});
    if (tried.contains(fixedNormalized)) {
      final message =
          'LLM предложил уже выполнявшуюся команду — остановлено, чтобы '
          'не зацикливаться. Причина от LLM: ${decision.reason}\n'
          'Последняя ошибка: ${_short(lastError)}';
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onFixInfo('action=stop, reason=LLM proposed duplicate command');
      hooks.onError(message);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return false;
    }
    tried.add(fixedNormalized);
    retryCounts[decision.fixedCommand] =
        (retryCounts[decision.fixedCommand] ?? 0) + 1;
    debugPrint('[Installer] Step ${step.step} LLM proposed NEW command');

    String resolvedFixed;
    try {
      resolvedFixed = await parameters.resolve(decision.fixedCommand);
    } catch (e) {
      final message = _short(e.toString());
      hooks.onError(message);
      hooks.onStatus(InstallerStepStatus.failed);
      hooks.onNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
      return false;
    }

    hooks.onNotice(
      'Шаг ${step.step}: LLM предлагает исправить команду:\n$resolvedFixed',
      InstallerNoticeKind.info,
    );
    hooks.onStatus(InstallerStepStatus.fixing);

    final effective = context.prepare(resolvedFixed);
    try {
      final result = await runner.run(effective);
      hooks.onLog(
        'LLM retry: $effective\nexitCode: ${result.exitCode}\n'
        '${result.stdout}${result.stderr}',
      );
      if (result.exitCode == 0) {
        _fixedSteps.add(step.step);
        hooks.onStatus(InstallerStepStatus.running);
        hooks.onFixInfo(
          'action=retry, fixed_command=${decision.fixedCommand}, '
          'reason=${decision.reason}',
        );
        hooks.onNotice(
          'Шаг ${step.step}: ${step.title} — исправлено LLM: $effective',
          InstallerNoticeKind.success,
        );
        return true;
      }

      final error =
          'Retry failed: $effective\n${result.stdout}${result.stderr}';
      hooks.onError(error);
      return _handleFailure(
        domain: domain,
        step: step,
        command: decision.fixedCommand,
        exitCode: result.exitCode,
        output: '${result.stdout}${result.stderr}',
        context: context,
        hooks: hooks,
      );
    } catch (e) {
      final error = 'Retry exception: $e';
      hooks.onLog(error);
      hooks.onError(error);
      hooks.onFixInfo('action=retry, exception=$e');
      return _handleFailure(
        domain: domain,
        step: step,
        command: decision.fixedCommand,
        exitCode: -1,
        output: error,
        context: context,
        hooks: hooks,
      );
    }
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
