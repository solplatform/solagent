import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../domain_ops/data/rag_documents_source.dart';
import '../../../domain_ops/execution/environment_probe_service.dart';
import '../../../domain_ops/execution/server_command_runner.dart';
import '../../../data/server_research_store.dart';
import '../../../domain_ops/logging/server_action_logger.dart';
import '../../../models/domain.dart';
import '../../../models/server_profile.dart';
import '../data/installer_rag_repository.dart';
import '../data/installer_state_store.dart';
import '../models/installer_notice.dart';
import '../models/installer_plan.dart';
import '../models/installer_step.dart';
import '../models/installer_step_progress.dart';
import '../models/installer_step_status.dart';
import '../parsing/installer_commands_extractor.dart';
import '../services/installer_parameter_service.dart';
import '../services/installer_plan_builder.dart';
import '../services/installer_step_command_provider.dart';
import '../services/installer_step_executor.dart';
import '../services/llm_fix_service.dart';

/// Контроллер экрана установки домена.
///
/// Связывает RAG-план, параметры пользователя, SSH-исполнитель и состояние UI,
/// не содержа в себе виджетов и глобального состояния Riverpod.
class InstallerController extends ChangeNotifier {
  final ServerProfile profile;
  final InstallerStateStore stateStore;
  final InstallerPlanBuilder planBuilder;
  final RagDocumentsSource Function(String backendUrl) sourceFactory;
  final InstallerParameterService parameters;
  final LlmFixService llmFixService;
  final InstallerCommandsExtractor commandsExtractor;
  final Future<bool> Function(String command, InstallerStep step)
      confirmDangerous;

  InstallerPlan? _plan;
  Map<int, InstallerStepProgress> _progress = {};
  final List<InstallerNotice> _notices = [];
  bool _isLoading = false;
  String? _loadError;
  bool _isResumed = false;
  bool _completionShown = false;
  bool _isExecuting = false;
  bool _disposed = false;
  EnvironmentFacts? _environmentFacts;

  ServerCommandRunner? _runner;
  ServerCommandRunner? _executorRunner;
  InstallerStepExecutor? _executor;
  ServerCommandRunner? _rootRunner;
  bool _isRoot = false;
  bool _statusRevalidationStarted = false;

  InstallerController({
    required this.profile,
    required this.stateStore,
    required this.planBuilder,
    required this.sourceFactory,
    required this.parameters,
    required this.llmFixService,
    required this.confirmDangerous,
    InstallerCommandsExtractor? commandsExtractor,
  }) : commandsExtractor = commandsExtractor ?? InstallerCommandsExtractor();

  InstallerPlan? get plan => _plan;
  Domain? get domain => _plan?.domain;
  List<InstallerNotice> get notices => List.unmodifiable(_notices);
  bool get isLoading => _isLoading;
  String? get loadError => _loadError;
  bool get isResumed => _isResumed;
  bool get isExecuting => _isExecuting;

  /// Последние факты о среде (pre-flight проверка окружения), если собраны.
  EnvironmentFacts? get environmentFacts => _environmentFacts;

  InstallerStepProgress progressFor(int step) =>
      _progress[step] ?? const InstallerStepProgress();

  void attachRunner(ServerCommandRunner? runner) {
    if (identical(_runner, runner)) return;
    _runner = runner;
    _statusRevalidationStarted = false;
    _notify();
    if (runner != null) {
      // Pre-flight: собрать факты о среде до начала установки (цель — установка).
      unawaited(_refreshEnvironmentFacts(runner));
      if (!_isLoading) {
        unawaited(_revalidateStatusesIfNeeded());
      }
    }
  }

  Future<void> initialize(Domain? requestedDomain) async {
    _loadError = null;
    _isLoading = true;
    _statusRevalidationStarted = false;
    _notices.clear();
    _notify();

    try {
      await parameters.load();
      final persisted = await stateStore.load(profile.id);
      if (persisted != null && persisted.plan.steps.isNotEmpty) {
        _applyPersisted(persisted);
        await _refreshPersistedPlanMetadata(persisted);
      } else if (requestedDomain == null) {
        _loadError = 'Домен не выбран. Выберите домен в чате и повторите.';
      } else {
        await _buildNewPlan(requestedDomain);
      }

      if (_plan != null) {
        await _ensureDomainParam();
        if (_isResumed) {
          await _revalidateStatusesIfNeeded();
        }
      }
    } catch (e) {
      _loadError = _cleanError(e);
      debugPrint('[Installer] initialize failed: $e');
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  void _applyPersisted(PersistedInstallerSession persisted) {
    _plan = persisted.plan;
    _progress = {
      for (final step in persisted.plan.steps)
        step.step: InstallerStepProgress(
          status: persisted.statuses[step.step] ?? InstallerStepStatus.pending,
        ),
    };
    _isResumed = true;
    _completionShown = false;
    final pending = _progress.values.where((p) => !p.status.isDone).length;
    _addNotice(
      'Загружено сохранённое состояние установки. Осталось шагов: $pending.',
      InstallerNoticeKind.info,
    );
  }

  /// При возобновлении обновляет метаданные шагов (title/checkCommand) из
  /// свежей документации, сохраняя статусы. Если checkCommand изменился,
  /// старый skipped-статус сбрасывается в pending (иначе шаг нельзя повторить).
  Future<void> _refreshPersistedPlanMetadata(
    PersistedInstallerSession persisted,
  ) async {
    try {
      final fresh = await planBuilder.build(persisted.plan.domain);
      if (fresh.plan.steps.isEmpty) return;

      final oldByStep = {
        for (final s in persisted.plan.steps) s.step: s,
      };
      final oldProgress = Map<int, InstallerStepProgress>.from(_progress);
      final mergedSteps = fresh.plan.steps.map((freshStep) {
        return freshStep;
      }).toList(growable: false);

      final newProgress = <int, InstallerStepProgress>{};
      for (final step in mergedSteps) {
        final oldStep = oldByStep[step.step];
        final oldState = oldProgress[step.step];
        var status = oldState?.status ?? InstallerStepStatus.pending;
        final checkChanged =
            oldStep != null && oldStep.checkCommand != step.checkCommand;
        if (checkChanged && status == InstallerStepStatus.skipped) {
          status = InstallerStepStatus.pending;
        }
        newProgress[step.step] = InstallerStepProgress(status: status);
      }

      _plan = fresh.plan.copyWith(steps: mergedSteps);
      _progress = newProgress;
      if (fresh.aboutText.isNotEmpty) {
        _notices.insert(
          0,
          InstallerNotice(
            kind: InstallerNoticeKind.info,
            message: fresh.aboutText,
          ),
        );
        _notify();
      }
      await _saveState();
      debugPrint('[Installer] refreshed plan metadata on resume');
    } catch (e) {
      debugPrint('[Installer] refresh persisted plan failed: $e');
    }
  }

  /// После возобновления сохранённой сессии проверяет статусы completed/skipped
  /// на реальном сервере: если компонент не найден (например, подключились к
  /// новой VM с тем же профилем/доменом), статус сбрасывается в pending.
  Future<void> _revalidateStatusesIfNeeded() async {
    if (_statusRevalidationStarted) return;
    final runner = _runner;
    final plan = _plan;
    if (!_isResumed || runner == null || plan == null || _isExecuting) return;
    _statusRevalidationStarted = true;
    try {
      final isRoot = await _resolveIsRoot(runner);
      final executor = _executorFor(runner, plan);
      var changed = false;
      for (final step in plan.steps) {
        final status = progressFor(step.step).status;
        if (!status.isDone) continue;
        if (step.checkCommand == null || step.checkCommand!.trim().isEmpty) {
          continue;
        }
        final result = await executor.checkStep(step: step, isRoot: isRoot);
        if (result.isAchieved) continue;
        final reason = result.isCheckError
            ? 'не удалось проверить на сервере'
            : 'на сервере не найдено';
        debugPrint(
          '[Installer] Step ${step.step} persisted ${status.name} -> pending '
          '($reason): ${result.describe()}',
        );
        _updateProgress(
          step.step,
          (p) => p.copyWith(
            status: InstallerStepStatus.pending,
            clearError: true,
          ),
        );
        _addNotice(
          'Шаг ${step.step}: ${step.title} — $reason, '
          'статус сброшен в «Ожидает».',
          InstallerNoticeKind.warning,
        );
        changed = true;
      }
      if (changed) await _saveState();
    } catch (e) {
      debugPrint('[Installer] status revalidation failed: $e');
    }
  }

  Future<void> _buildNewPlan(Domain domain) async {
    final result = await planBuilder.build(domain);
    _plan = result.plan;
    _progress = {
      for (final step in result.plan.steps)
        step.step: const InstallerStepProgress(),
    };
    _isResumed = false;
    _completionShown = false;
    if (result.aboutText.isNotEmpty) {
      _addNotice(result.aboutText, InstallerNoticeKind.info);
    }
    await _saveState();
  }

  Future<void> _ensureDomainParam() async {
    try {
      await parameters.ensureDomain();
    } catch (e) {
      debugPrint('[Installer] domain param not provided: $e');
      _addNotice(
        'Параметр <domain> не задан — он будет запрошен перед выполнением команд.',
        InstallerNoticeKind.warning,
      );
    }
  }

  Future<void> executeStep(InstallerStep step) => _runStep(step, force: false);

  /// Принудительно переустанавливает/обновляет шаг, даже если checkCommand
  /// уже возвращает 0 (precheck пропускается).
  Future<void> updateStep(InstallerStep step) => _runStep(step, force: true);

  Future<void> _runStep(InstallerStep step, {required bool force}) async {
    if (_isExecuting) return;
    final currentPlan = _plan;
    final runner = _runner;
    if (currentPlan == null) return;
    if (runner == null) {
      _addNotice('Нет SSH-подключения к серверу.', InstallerNoticeKind.error);
      return;
    }

    _isExecuting = true;
    _completionShown = false;
    _notify();
    try {
      await _refreshEnvironmentFacts(runner);
      final isRoot = await _resolveIsRoot(runner);
      final executor = _executorFor(runner, currentPlan);
      final hooks = _buildHooks(step);
      // Всегда перечитываем команды шага из свежей документации при запуске
      // (повтор/перезапуск подхватывает актуальные инструкции).
      final stepToRun = step.copyWith(commands: const []);
      // Повтор упавшего шага: если проверка цели уже зелёная, не помечаем
      // шаг как «пропущено», а фиксируем выполнение (completed).
      final wasFailed =
          _progress[step.step]?.status == InstallerStepStatus.failed;
      await executor.executeStep(
        domain: currentPlan.domain,
        step: stepToRun,
        isRoot: isRoot,
        hooks: hooks,
        force: force,
        retryAfterFailure: wasFailed && !force,
      );
    } catch (e) {
      final message = _cleanError(e);
      _updateProgress(
        step.step,
        (p) => p.copyWith(status: InstallerStepStatus.failed, error: message),
      );
      _addNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
    } finally {
      _isExecuting = false;
      await _saveState();
      await _logStepToServer(step.step);
      await _maybeShowCompletion();
      _notify();
    }
  }

  /// Удаляет компоненты шага по RAG-командам (`quickstart/uninstall/`).
  Future<void> uninstallStep(InstallerStep step) async {
    if (_isExecuting) return;
    final currentPlan = _plan;
    final runner = _runner;
    if (currentPlan == null) return;
    if (runner == null) {
      _addNotice('Нет SSH-подключения к серверу.', InstallerNoticeKind.error);
      return;
    }

    _isExecuting = true;
    _completionShown = false;
    _notify();
    try {
      await _refreshEnvironmentFacts(runner);
      final isRoot = await _resolveIsRoot(runner);
      final executor = _executorFor(runner, currentPlan);
      final hooks = _buildHooks(step);
      await executor.uninstallStep(
        domain: currentPlan.domain,
        step: step,
        isRoot: isRoot,
        hooks: hooks,
      );
    } catch (e) {
      final message = _cleanError(e);
      _updateProgress(
        step.step,
        (p) => p.copyWith(status: InstallerStepStatus.failed, error: message),
      );
      _addNotice('Шаг ${step.step}: $message', InstallerNoticeKind.error);
    } finally {
      _isExecuting = false;
      await _saveState();
      await _logStepToServer(step.step, verb: 'remove');
      _notify();
    }
  }

  Future<bool> _resolveIsRoot(ServerCommandRunner runner) async {
    if (identical(_rootRunner, runner)) return _isRoot;
    _rootRunner = runner;
    _isRoot = await runner.isRoot();
    debugPrint('[Installer] isRoot=$_isRoot');
    return _isRoot;
  }

  /// Обновить факты о среде перед выполнением шага (чтобы LLM-fix и
  /// диагностика опирались на актуальное состояние сервера).
  Future<void> _refreshEnvironmentFacts(ServerCommandRunner runner) async {
    try {
      final facts = await EnvironmentProbeService(runner).collect();
      if (!facts.isEmpty) {
        _environmentFacts = facts;
        await ServerResearchStore().saveFacts(profile.id, facts);
        _notify();
        debugPrint(
          '[Installer] environment facts refreshed (${facts.sections.length} sections)',
        );
      } else if (facts.error.isNotEmpty) {
        debugPrint('[Installer] environment probe error: ${facts.error}');
      }
    } catch (e) {
      debugPrint('[Installer] environment facts refresh failed: $e');
    }
  }

  InstallerStepExecutor _executorFor(
    ServerCommandRunner runner,
    InstallerPlan plan,
  ) {
    if (identical(_executorRunner, runner) && _executor != null) {
      return _executor!;
    }
    final rag = InstallerRagRepository(sourceFactory(plan.backendUrl));
    final executor = InstallerStepExecutor(
      runner: runner,
      commandProvider: InstallerStepCommandProvider(
        rag: rag,
        extractor: commandsExtractor,
      ),
      parameters: parameters,
      llmFixService: llmFixService,
      researchContextLoader: () => ServerResearchStore().buildPromptContext(
        profile.id,
        maxFactsChars: 12000,
        maxReportChars: 6000,
      ),
      ragDocsLoader: (domain, step) async {
        final docs = await rag.stepDocuments(domain, step);
        return docs.map((d) => d.text).join('\n\n---\n\n');
      },
    );
    _executorRunner = runner;
    _executor = executor;
    return executor;
  }

  InstallerStepExecutionHooks _buildHooks(InstallerStep step) {
    return InstallerStepExecutionHooks(
      onStatus: (status) => _updateProgress(
        step.step,
        (p) => p.copyWith(
          status: status,
          clearError: status == InstallerStepStatus.running ||
              status == InstallerStepStatus.pending ||
              status.isDone,
          clearLlmFixInfo: status == InstallerStepStatus.running ||
              status == InstallerStepStatus.pending,
        ),
      ),
      onLog: (entry) => _updateProgress(
        step.step,
        (p) => p.copyWith(
          outputLog: p.outputLog.isEmpty ? entry : '${p.outputLog}\n$entry',
        ),
      ),
      onFixInfo: (info) => _updateProgress(
        step.step,
        (p) => p.copyWith(llmFixInfo: info),
      ),
      onError: (error) => _updateProgress(
        step.step,
        (p) => p.copyWith(error: error),
      ),
      onNotice: (message, kind) => _addNotice(message, kind),
      onCommandsLoaded: (commands) {
        final plan = _plan;
        if (plan == null) return;
        final updated = step.copyWith(commands: commands);
        _plan = plan.replaceStep(updated);
        unawaited(_saveState());
        _notify();
      },
      confirmDangerous: confirmDangerous,
    );
  }

  Future<void> skipStep(InstallerStep step) async {
    if (_isExecuting) return;
    _updateProgress(
      step.step,
      (p) => p.copyWith(
        status: InstallerStepStatus.skipped,
        clearError: true,
      ),
    );
    _addNotice(
      'Шаг ${step.step}: ${step.title} — пропущен пользователем.',
      InstallerNoticeKind.warning,
    );
    await _saveState();
    await _maybeShowCompletion();
  }

  Future<void> restart() async {
    if (_isExecuting) return;
    final previousDomain = _plan?.domain;
    await stateStore.clear(profile.id);
    await parameters.clear();
    _plan = null;
    _progress = {};
    _environmentFacts = null;
    _notices.clear();
    _loadError = null;
    _isResumed = false;
    _completionShown = false;
    _statusRevalidationStarted = false;
    _executor = null;
    _executorRunner = null;
    _rootRunner = null;
    _notify();
    await initialize(previousDomain);
  }

  Future<void> _maybeShowCompletion() async {
    final plan = _plan;
    if (plan == null || plan.steps.isEmpty || _completionShown) return;
    final allDone = plan.steps.every((s) => progressFor(s.step).status.isDone);
    if (!allDone) return;
    _completionShown = true;
    await stateStore.clear(profile.id);
    final rag = InstallerRagRepository(sourceFactory(plan.backendUrl));
    try {
      final text = await rag.completionText(plan.domain);
      if (text.isNotEmpty) {
        _addNotice(
          _substituteCompletion(parameters, text),
          InstallerNoticeKind.success,
        );
      }
    } catch (e) {
      debugPrint('[Installer] completion RAG failed: $e');
    }
    try {
      final text = await rag.verificationText(plan.domain);
      if (text.isNotEmpty) {
        _addNotice(
          'Проверка поднятого сервера:\n'
          '${_substituteCompletion(parameters, text)}',
          InstallerNoticeKind.info,
        );
      }
    } catch (e) {
      debugPrint('[Installer] verification RAG failed: $e');
    }
  }

  /// Подставляет известные параметры, а неизвестные плейсхолдеры заменяет
  /// прочерком (как приглашение в Android-клиенте, когда пароль неизвестен).
  String _substituteCompletion(
    InstallerParameterService parameters,
    String text,
  ) {
    final substituted = parameters.substituteKnown(text);
    return substituted.replaceAll(RegExp(r'<[a-zA-Z][a-zA-Z0-9_-]*>'), '—');
  }

  Future<void> _logStepToServer(int stepNumber,
      {String verb = 'install'}) async {
    final runner = _runner;
    final plan = _plan;
    if (runner == null || plan == null) return;
    final step = plan.findByStep(stepNumber);
    final progress = progressFor(stepNumber);
    if (step == null) return;
    await ServerActionLogger(runner).log(
      action: '$verb step ${step.step}: ${step.title}',
      status: progress.status.name,
      detail: progress.error ?? progress.llmFixInfo,
    );
  }

  void _updateProgress(
    int step,
    InstallerStepProgress Function(InstallerStepProgress current) update,
  ) {
    final current = _progress[step] ?? const InstallerStepProgress();
    _progress = {..._progress, step: update(current)};
    _notify();
  }

  void _addNotice(String message, InstallerNoticeKind kind) {
    _notices.add(InstallerNotice(kind: kind, message: message));
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _saveState() async {
    final plan = _plan;
    if (plan == null) return;
    final statuses = {
      for (final entry in _progress.entries) entry.key: entry.value.status,
    };
    try {
      await stateStore.save(profile.id, plan, statuses);
    } catch (e) {
      debugPrint('[Installer] save state failed: $e');
    }
  }

  String _cleanError(Object error) =>
      error.toString().replaceFirst('Exception: ', '');
}
