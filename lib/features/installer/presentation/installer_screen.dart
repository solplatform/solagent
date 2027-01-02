import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_provider.dart';
import '../../../core/theme/locale_provider.dart';
import '../../../data/active_domain_store.dart';
import '../../../data/domain_store.dart';
import '../../../data/llm_profile_store.dart';
import '../../../domain_ops/connection/server_connection_controller.dart';
import '../../../domain_ops/data/rag_documents_source.dart';
import '../../../domain_ops/execution/environment_probe_service.dart';
import '../../../domain_ops/presentation/host_key_dialogs.dart';
import '../../../l10n/l10n.dart';
import '../../../models/domain.dart';
import '../../../models/server_profile.dart';
import '../../../ssh/host_key_store.dart';
import '../../../ssh/key_storage.dart';
import '../../chat/chat_service.dart';
import '../controller/installer_controller.dart';
import '../data/installer_state_store.dart';
import '../models/installer_parameter.dart';
import '../models/installer_step.dart';
import '../services/installer_llm_fix_service.dart';
import '../services/installer_parameter_service.dart';
import '../services/installer_plan_builder.dart';
import '../services/installer_step_executor.dart';
import 'dialogs/installer_parameter_dialog.dart';
import 'widgets/installer_connection_banner.dart';
import 'widgets/installer_notices_panel.dart';
import 'widgets/installer_progress_header.dart';
import 'widgets/installer_step_list.dart';

/// Отдельный экран установки домена (не смешан с чатом/настройкой/удалением).
class InstallerScreen extends ConsumerStatefulWidget {
  final ServerProfile profile;
  final SshKeyStorage keyStorage;
  final HostKeyStore hostKeyStore;

  const InstallerScreen({
    super.key,
    required this.profile,
    required this.keyStorage,
    required this.hostKeyStore,
  });

  @override
  ConsumerState<InstallerScreen> createState() => _InstallerScreenState();
}

class _InstallerScreenState extends ConsumerState<InstallerScreen> {
  late final ServerConnectionController _connection;
  late final InstallerController _installer;

  @override
  void initState() {
    super.initState();
    final dio = ref.read(dioProvider);
    final llmStore = ref.read(llmProfileStoreProvider);
    RagDocumentsSource sourceFactory(String backendUrl) =>
        BackendRagDocumentsSource(backendUrl);

    // Initialize localization context for static services
    InstallerParameterService.setLocalizationContext(context);
    InstallerStepExecutor.setLocalizationContext(context);

    _connection = ServerConnectionController(
      keyStorage: widget.keyStorage,
      hostKeyStore: widget.hostKeyStore,
    );
    _installer = InstallerController(
      profile: widget.profile,
      stateStore: InstallerStateStore(),
      planBuilder: InstallerPlanBuilder(
        sourceFactory: sourceFactory,
        languageCode: _resolveLanguageCode(),
      ),
      sourceFactory: sourceFactory,
      parameters: InstallerParameterService(
        requester: _requestParameter,
        profileId: widget.profile.id,
      ),
      llmFixService: InstallerLlmFixService(
        llmStore: llmStore,
        chatService: ChatService(dio),
      ),
      confirmDangerous: _confirmDangerous,
    );

    _connection.addListener(_syncRunner);
    _init();
  }

  String _resolveLanguageCode() {
    final selected = ref.read(localeProvider)?.languageCode;
    if (selected == 'ru' || selected == 'en') return selected!;
    for (final locale in WidgetsBinding.instance.platformDispatcher.locales) {
      if (locale.languageCode == 'ru' || locale.languageCode == 'en') {
        return locale.languageCode;
      }
    }
    return 'en';
  }

  Future<void> _init() async {
    unawaited(_connect());

    Domain? domain;
    try {
      final activeStore = ref.read(activeDomainStoreProvider);
      final domainStore = ref.read(domainStoreProvider);
      final activeId = await activeStore.getActiveDomainId();
      if (activeId != null) {
        try {
          domain = await domainStore.getById(activeId);
        } catch (_) {
          domain = null;
        }
      }
    } catch (e) {
      debugPrint('[InstallerScreen] active domain load failed: $e');
    }
    if (!mounted) return;
    await _installer.initialize(domain);
  }

  Future<void> _connect() async {
    await _connection.connect(
      widget.profile,
      onUnknownHostKey: (fingerprint) async =>
          mounted ? showUnknownHostKeyDialog(context, fingerprint) : false,
      onHostKeyMismatch: (saved, fingerprint) async => mounted
          ? showHostKeyMismatchDialog(context, saved, fingerprint)
          : false,
    );
  }

  void _syncRunner() {
    _installer.attachRunner(_connection.runner);
  }

  Future<String?> _requestParameter(InstallerParameterRequest request) {
    if (!mounted) return Future.value(null);
    return showInstallerParameterDialog(context, request);
  }

  Future<bool> _confirmDangerous(String command, InstallerStep step) async {
    // Без лишних подтверждений: команды шага выполняются сразу.
    return true;
  }

  Future<void> _confirmUninstall(InstallerStep step) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.uninstallStepConfirmTitle(step.step)),
            content: Text(
              l10n.uninstallStepConfirmMessage(step.title),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(l10n.delete),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    await _installer.uninstallStep(step);
  }

  Future<void> _confirmRestart() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.resetInstallConfirmTitle),
            content: Text(l10n.resetInstallConfirmMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(l10n.resetInstallButton),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    await _installer.restart();
  }

  @override
  void dispose() {
    _connection.removeListener(_syncRunner);
    _connection.dispose();
    _installer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_connection, _installer]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final l10n = AppLocalizations.of(context);
        final domain = _installer.domain;
        return Scaffold(
          appBar: AppBar(
            title: Text(
              domain == null
                  ? l10n.installerDomainOnly
                  : l10n.installerDialogTitle(domain.name),
            ),
            actions: [
              IconButton(
                tooltip: l10n.installerResetTooltip,
                onPressed: _installer.plan == null || _installer.isExecuting
                    ? null
                    : _confirmRestart,
                icon: const Icon(Icons.restart_alt),
              ),
            ],
          ),
          body: _buildBody(theme),
        );
      },
    );
  }

  Widget _buildBody(ThemeData theme) {
    final l10n = AppLocalizations.of(context);
    final plan = _installer.plan;

    if (_installer.isLoading && plan == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text(l10n.installerLoadingPlan),
          ],
        ),
      );
    }

    if (plan == null) {
      final error =
          _installer.loadError ?? l10n.installerLoadErrorFallback;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 48,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              SelectableText(error, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _init,
                icon: const Icon(Icons.refresh),
                label: Text(l10n.installerRetryButton),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        InstallerConnectionBanner(connection: _connection, onRetry: _connect),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              InstallerProgressHeader(
                plan: plan,
                progressFor: _installer.progressFor,
              ),
              if (_installer.environmentFacts != null) ...[
                const SizedBox(height: 8),
                _EnvironmentFactsCard(facts: _installer.environmentFacts!),
              ],
              if (_installer.notices.isNotEmpty) ...[
                const SizedBox(height: 8),
                InstallerNoticesPanel(notices: _installer.notices),
              ],
              const SizedBox(height: 8),
              if (_installer.isExecuting)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              InstallerStepList(
                steps: plan.steps,
                progressFor: _installer.progressFor,
                enabled: _connection.isConnected && !_installer.isExecuting,
                onExecute: _installer.executeStep,
                onUpdate: _installer.updateStep,
                onDelete: (step) => _confirmUninstall(step),
                onSkip: _installer.skipStep,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Pre-flight карточка «Проверка окружения»: детерминированные факты о сервере,
/// собранные перед установкой (ОС, права, порты, сервисы, docker).
class _EnvironmentFactsCard extends StatelessWidget {
  final EnvironmentFacts facts;

  const _EnvironmentFactsCard({required this.facts});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final label = facts.collectedAt.toLocal().toString();
    final stamp = label.length >= 19 ? label.substring(0, 19) : label;
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.fact_check_outlined),
        title: Text(l10n.environmentCheckTitle),
        subtitle: Text(
          l10n.installerEnvironmentUpdated(stamp),
          style: theme.textTheme.bodySmall,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            facts.toPromptText(maxLength: 4000),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
          ),
        ],
      ),
    );
  }
}
