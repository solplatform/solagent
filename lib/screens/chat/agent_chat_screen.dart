import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:file_selector/file_selector.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:uuid/uuid.dart';

import '../../core/exceptions.dart';
import '../../core/network/api_provider.dart';
import '../../data/active_domain_store.dart';
import '../../data/domain_store.dart';
import '../../data/llm_profile_store.dart';
import '../../data/chat_history_store.dart';
import '../../data/server_research_store.dart';
import '../../domain_ops/execution/environment_probe_service.dart';
import '../../domain_ops/execution/server_command_runner.dart';
import '../../features/chat/backend_service.dart';
import '../../features/chat/chat_service.dart';
import '../../features/settings/settings_provider.dart';
import '../../l10n/l10n.dart';
import '../../models/domain.dart';
import '../../models/llm_profile.dart';
import '../../models/server_profile.dart';
import '../../ssh/host_key_store.dart';
import '../../ssh/key_storage.dart';
import '../../ssh/ssh_client_service.dart';
import '../../ssh/ssh_errors.dart';
import '../../services/attachment/attachment_factory.dart';
import '../../tools/agent_event.dart';
import '../../tools/agent_mode.dart';
import '../../tools/agent_provider.dart';
import '../../features/chat/rag_status_provider.dart';

class AgentChatScreen extends ConsumerStatefulWidget {
  final ServerProfile profile;
  final SshKeyStorage keyStorage;
  final HostKeyStore hostKeyStore;

  /// Начальный режим работы агента (чат / исследование / диагностика).
  final AgentMode initialMode;

  const AgentChatScreen({
    super.key,
    required this.profile,
    required this.keyStorage,
    required this.hostKeyStore,
    this.initialMode = AgentMode.consultant,
  });

  @override
  ConsumerState<AgentChatScreen> createState() => _AgentChatScreenState();
}

class _AgentChatScreenState extends ConsumerState<AgentChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  AgentMode _mode = AgentMode.consultant;
  String? _environmentContext;
  final ServerResearchStore _researchStore = ServerResearchStore();
  bool _refreshFactsOnNextSend = false;
  late final ChatService _chatService;
  late final ChatHistoryStore _historyStore;
  SshClientService? _sshService;
  String? _privateKey;
  SshConnectionState _connectionState = SshConnectionState.disconnected;
  bool _isProcessing = false;
  bool _showHitlDialog = false;
  Map<String, dynamic>? _hitlArguments;
  Completer<bool>? _hitlCompleter; // Для асинхронного ожидания HITL

  /// Прикреплённый файл (один файл, как на главном экране)
  String? _attachedFileName;
  List<int>? _attachedFileBytes;
  String? _attachedFileMimeType;

  // Навигация по истории сообщений (↑ ↓)
  int _historyIndex = -1;
  List<String> get _userMessages =>
      _messages.where((m) => m.role == ChatMessageRole.user).map((m) => m.content).toList();

  String get _chatId => widget.profile.id;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _refreshFactsOnNextSend = widget.initialMode == AgentMode.research;
    _chatService = ChatService(ref.read(dioProvider));
    _historyStore = ChatHistoryStore();
    _loadHistory();
    _loadStoredEnvironmentContext();
    _loadAndConnect();
  }

  /// Загрузить историю чата из хранилища.
  Future<void> _loadHistory() async {
    final history = await _historyStore.load(_chatId);
    if (mounted) {
      setState(() {
        // Все сообщения — свёрнуты по умолчанию (isExpanded=false)
        _messages.clear();
        _messages.addAll(history);
      });
    }
  }

  /// Сохранить текущие сообщения в хранилище.
  Future<void> _saveHistory() async {
    await _historyStore.save(_chatId, _messages);
  }

  /// Добавить сообщение и сохранить.
  Future<void> _addMessageAndSave({
    required String content,
    required ChatMessageRole role,
    required ChatMessageType type,
    Map<String, dynamic> metadata = const {},
  }) async {
    final msg = ChatMessage(
      id: const Uuid().v4(),
      role: role,
      content: content,
      timestamp: DateTime.now(),
      type: type,
      metadata: metadata,
    );
    setState(() {
      _messages.add(msg);
    });
    _scrollToBottom();
    await _saveHistory();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    _sshService?.dispose();
    super.dispose();
  }

  Future<void> _loadAndConnect() async {
    debugPrint('[AgentChat] _loadAndConnect START profile=${widget.profile.label} host=${widget.profile.host} keyId=${widget.profile.keyId}');
    try {
      final pem = await widget.keyStorage.readPrivateKey(widget.profile.keyId);
      debugPrint('[AgentChat] readPrivateKey result: ${pem == null ? 'null' : 'length=${pem.length}'}');
      if (pem == null || pem.isEmpty) {
        if (mounted) {
          final l10n = AppLocalizations.of(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.errorKeyNotFound),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
        return;
      }
      _privateKey = pem;
      debugPrint('[AgentChat] privateKey loaded, starting SSH service');
      _sshService = SshClientService();
      _sshService!.onStateChanged.listen((state) {
        if (mounted) {
          setState(() => _connectionState = state);
        }
      });
      setState(() => _connectionState = SshConnectionState.connecting);
      await _sshService!.connect(
        widget.profile,
        _privateKey!,
        onUnknownHostKey: _handleUnknownHostKey,
        onHostKeyMismatch: _handleHostKeyMismatch,
      );
    } on SshConnectionException catch (e) {
      if (mounted) {
        setState(() => _connectionState = SshConnectionState.error);
        _addErrorMessage(e.rawMessage ?? 'Connection failed');
      }
    } on Exception catch (e) {
      if (mounted) {
        setState(() => _connectionState = SshConnectionState.error);
        _addErrorMessage(e.toString());
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Навигация по истории сообщений (↑ ↓)
  void _navigateHistory(int direction) {
    final messages = _userMessages;
    if (messages.isEmpty) return;

    if (direction > 0) {
      if (_historyIndex < messages.length - 1) {
        _historyIndex++;
        _controller.text = messages[_historyIndex];
        _controller.selection = TextSelection.fromPosition(
          TextPosition(offset: _controller.text.length),
        );
      }
    } else {
      if (_historyIndex > 0) {
        _historyIndex--;
        _controller.text = messages[_historyIndex];
        _controller.selection = TextSelection.fromPosition(
          TextPosition(offset: _controller.text.length),
        );
      } else if (_historyIndex == 0) {
        _historyIndex = -1;
        _controller.clear();
      }
    }
    setState(() {});
  }

  bool get _isDesktop =>
      !kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);
  bool get _isMobile =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  void _addUserMessage(String text, {Map<String, dynamic> metadata = const {}}) {
    _addMessageAndSave(
      content: text,
      role: ChatMessageRole.user,
      type: ChatMessageType.text,
      metadata: metadata,
    );
  }

  void _addToolCallMessage(String toolName, Map<String, dynamic> args) {
    final l10n = AppLocalizations.of(context);
    final text = l10n.agentToolCallMessage(toolName);
    _addMessageAndSave(
      content: text,
      role: ChatMessageRole.assistant,
      type: ChatMessageType.toolCall,
      metadata: {'toolName': toolName, 'args': args},
    );
  }

  void _addToolResultMessage(
    String toolName,
    String stdout,
    String stderr,
    int? exitCode,
    bool success,
  ) {
    final shortOutput = stdout.length > 300 ? '${stdout.substring(0, 300)}...' : stdout;
    final display = shortOutput.isNotEmpty
        ? 'stdout:\n$shortOutput${stderr.isNotEmpty ? '\nstderr: $stderr' : ''}\nexitCode: $exitCode'
        : (stderr.isNotEmpty
            ? 'stderr: $stderr\nexitCode: $exitCode'
            : 'exitCode: $exitCode');
    final l10n = AppLocalizations.of(context);
    final text = l10n.agentToolResultMessage(toolName, display);
    _addMessageAndSave(
      content: text,
      role: ChatMessageRole.assistant,
      type: ChatMessageType.toolResult,
      metadata: {
        'toolName': toolName,
        'stdout': stdout,
        'stderr': stderr,
        'exitCode': exitCode,
        'success': success,
      },
    );
  }

  void _addHitlRequest(String toolName, Map<String, dynamic> args) {
    setState(() {
      _showHitlDialog = true;
      _hitlArguments = args;
    });
  }

  void _addFinalAnswer(String text) {
    _addMessageAndSave(
      content: text,
      role: ChatMessageRole.assistant,
      type: ChatMessageType.finalAnswer,
    );
  }

  void _addErrorMessage(String message) {
    final l10n = AppLocalizations.of(context);
    final text = '${l10n.agentErrorPrefix} $message';
    _addMessageAndSave(
      content: text,
      role: ChatMessageRole.assistant,
      type: ChatMessageType.error,
    );
  }

  void _addCancelledMessage() {
    final l10n = AppLocalizations.of(context);
    final text = l10n.agentHitlCancelledMessage;
    _addMessageAndSave(
      content: text,
      role: ChatMessageRole.assistant,
      type: ChatMessageType.hitlCancelled,
    );
  }

  Future<bool> _handleUnknownHostKey(String fingerprintSha256) async {
    if (!mounted) return false;
    final l10n = AppLocalizations.of(context);
    final trusted = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.hostKeyDialogTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.hostKeyDialogFingerprintLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SelectableText(fingerprintSha256, style: const TextStyle(fontFamily: 'monospace')),
                const SizedBox(height: 12),
                Text(l10n.hostKeyDialogMessage, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.hostKeyDialogCancelButton)),
              FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.hostKeyDialogTrustButton)),
            ],
          ),
        ) ?? false;
    return trusted;
  }

  Future<bool> _handleHostKeyMismatch(String savedFingerprint, String newFingerprint) async {
    if (!mounted) return false;
    final l10n = AppLocalizations.of(context);
    final trusted = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.hostKeyDialogTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.hostKeyDialogFingerprintLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SelectableText(newFingerprint, style: const TextStyle(fontFamily: 'monospace')),
                const SizedBox(height: 12),
                Text(l10n.hostKeyDialogChangedMessage, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.hostKeyDialogCancelButton)),
              FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.hostKeyDialogTrustButton)),
            ],
          ),
        ) ?? false;
    return trusted;
  }

  Future<void> _processQuestion(String question) async {
    if (_sshService == null || _connectionState != SshConnectionState.connected) {
      final l10n = AppLocalizations.of(context);
      _addErrorMessage(l10n.errorConnectionFailed);
      return;
    }
    if (_isProcessing) return;

    // Читаем activeDomainId → domain → profile → apiKey
    final activeStore = ref.read(activeDomainStoreProvider);
    final domainStore = ref.read(domainStoreProvider);
    final llmStore = ref.read(llmProfileStoreProvider);

    final activeDomainId = await activeStore.getActiveDomainId();
    if (activeDomainId == null) {
      _addErrorMessage('setupRequiredMessage');
      return;
    }

    Domain? domain;
    try {
      domain = await domainStore.getById(activeDomainId);
    } catch (_) {
      domain = null;
    }
    if (domain == null) {
      _addErrorMessage('setupRequiredDomain');
      return;
    }

    if (domain.llmProfileId == null) {
      _addErrorMessage('setupRequiredProfile');
      return;
    }

    LlmProfile? profile;
    try {
      profile = await llmStore.getById(domain.llmProfileId!);
    } catch (_) {
      profile = null;
    }
    if (profile == null) {
      _addErrorMessage('setupRequiredProfile');
      return;
    }

    final apiKey = await llmStore.getApiKey(profile.id);
    if (apiKey == null || apiKey.trim().isEmpty) {
      _addErrorMessage('setupRequiredMessage');
      return;
    }

    // Если есть новый прикреплённый файл — загружаем его
    String? attachmentId;
    String? mimeType;
    String? fileNameForDisplay;
    if (_attachedFileBytes != null) {
      try {
        final factory = AttachmentFactory(
          dio: ref.read(dioProvider),
          llmProfile: profile,
          apiKey: apiKey,
        );
        final uploader = factory.createUploader();
        attachmentId = await uploader.upload(
          _attachedFileBytes!,
          _attachedFileName!,
          _attachedFileMimeType ?? 'application/octet-stream',
        );
        mimeType = _attachedFileMimeType;
        fileNameForDisplay = _attachedFileName;
      } catch (e) {
        if (mounted) _addErrorMessage(e.toString().replaceFirst('Exception: ', ''));
        return;
      }
    } else {
      // Нет нового файла — ищем attachmentId в последнем user-сообщении с файлом
      for (var i = _messages.length - 1; i >= 0; i--) {
        final msg = _messages[i];
        if (msg.role == ChatMessageRole.user) {
          final aid = msg.metadata['attachmentId'] as String?;
          if (aid != null && aid.isNotEmpty) {
            attachmentId = aid;
            fileNameForDisplay = msg.metadata['attachmentName'] as String?;
            break;
          }
        }
      }
    }

    // Формируем текст сообщения: если есть файл — показываем имя файла + вопрос
    final displayText = fileNameForDisplay != null
        ? '[$fileNameForDisplay]\n\n$question'.trim()
        : question;

    // Сохраняем attachmentId в metadata если есть
    final metadata = attachmentId != null
        ? {'attachmentId': attachmentId, 'attachmentName': fileNameForDisplay}
        : <String, dynamic>{};

    final history = _buildAgentHistory();
    _addUserMessage(displayText, metadata: metadata);
    setState(() => _isProcessing = true);
    try {
      final backendUrl = domain.backendUrl ?? SettingsNotifier.effectiveBackendUrl;
      await _ensureEnvironmentContext(domain, backendUrl);
      final provider = AgentProvider(
        chatService: _chatService,
        sshService: _sshService!,
        profile: profile,
        apiKey: apiKey,
        backendService: BackendService(backendUrl),
        ragEnabled: !ref.read(ragStatusProvider).isNoRag,
        mode: _mode,
        userInputCallback: ({
          required prompt,
          required kind,
          required options,
          required field,
        }) async {
          return await _showUserInputDialogWidget(
            prompt: prompt,
            kind: kind,
            options: options,
            field: field,
          );
        },
      );

      await provider.processQuestionWithServer(
        question: question, profile: widget.profile, sshService: _sshService!,
        onEvent: _onAgentEvent, privateKeyPem: _privateKey!,
        onUnknownHostKey: _handleUnknownHostKey, onHostKeyMismatch: _handleHostKeyMismatch,
        attachmentId: attachmentId,
        mimeType: mimeType,
        history: history,
        environmentContext: _environmentContext,
      );
    } on AttachmentExpiredException catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        _addErrorMessage(l10n.attachmentExpiredMessage(e.providerName));
      }
    } catch (e) {
      if (mounted) _addErrorMessage(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  /// История предыдущих ходов для агента (последние 30 текстовых сообщений).
  List<Map<String, dynamic>> _buildAgentHistory() {
    final relevant = _messages.where((m) {
      if (m.role == ChatMessageRole.system) return false;
      if (m.type != ChatMessageType.text &&
          m.type != ChatMessageType.finalAnswer) {
        return false;
      }
      return m.content.trim().isNotEmpty;
    }).toList();
    final start = relevant.length > 30 ? relevant.length - 30 : 0;
    final history = <Map<String, dynamic>>[];
    for (final m in relevant.sublist(start)) {
      final content = m.content.length > 6000
          ? '${m.content.substring(0, 6000)}…'
          : m.content;
      history.add({
        'role': m.role == ChatMessageRole.user ? 'user' : 'assistant',
        'content': content,
      });
    }
    return history;
  }

  /// Загрузить сохранённый контекст исследования (факты + прошлые отчёты).
  Future<void> _loadStoredEnvironmentContext() async {
    try {
      final ctx = await _researchStore.buildPromptContext(widget.profile.id);
      if (!mounted) return;
      setState(() => _environmentContext = ctx.isEmpty ? null : ctx);
    } catch (e) {
      debugPrint('[AgentChat] stored research context load failed: $e');
    }
  }

  /// Подготовить контекст для промпта:
  /// 1) факты среды — из хранилища или свежая SSH-разведка (в research-режиме
  ///    или если сохранённых фактов ещё нет);
  /// 2) сохранённые отчёты research/diagnostics из `ServerResearchStore`;
  /// 3) доменный чек-лист из RAG (для research/diagnostics).
  ///
  /// Результат сохраняется в хранилище и ВСЕГДА добавляется в промпт.
  Future<void> _ensureEnvironmentContext(Domain domain, String backendUrl) async {
    final needsChecklist = _mode != AgentMode.consultant;
    var snapshot = await _researchStore.load(widget.profile.id);

    // Актуальность: в research/diagnostics разведка обновляется перед каждым
    // запросом; в обычном чате — по истечении TTL или если фактов ещё нет.
    final ttl = ServerResearchSnapshot.defaultFactsTtl;
    final factsStale = snapshot.isFactsStale(ttl: ttl);
    final alwaysRefreshFacts =
        _mode == AgentMode.research || _mode == AgentMode.diagnostics;
    final needRefreshFacts = _refreshFactsOnNextSend ||
        alwaysRefreshFacts ||
        !snapshot.hasFacts ||
        factsStale;
    if (needRefreshFacts) {
      debugPrint(
        '[AgentChat] refreshing environment facts (mode=${_mode.id}, '
        'force=$_refreshFactsOnNextSend, always=$alwaysRefreshFacts, '
        'hasFacts=${snapshot.hasFacts}, stale=$factsStale)',
      );
      final ssh = _sshService;
      if (ssh != null) {
        try {
          final facts = await EnvironmentProbeService(
            SshServerCommandRunner(ssh),
          ).collect();
          if (!facts.isEmpty) {
            snapshot = await _researchStore.saveFacts(widget.profile.id, facts);
          } else if (facts.error.isNotEmpty) {
            debugPrint('[AgentChat] env probe error: ${facts.error}');
          }
        } catch (e) {
          debugPrint('[AgentChat] env probe failed: $e');
        }
      }
      _refreshFactsOnNextSend = false;
    }

    final parts = <String>[];
    final storedContext = ServerResearchStore.snapshotToPromptContext(
      snapshot,
      stalenessTtl: ttl,
    );
    if (storedContext.trim().isNotEmpty) parts.add(storedContext);

    if (needsChecklist) {
      try {
        final query = _mode == AgentMode.research
            ? 'research environment checklist'
            : 'diagnostics troubleshooting checklist';
        final result = await BackendService(backendUrl).retrieve(
          domain: domain.value,
          question: query,
          k: 1,
        );
        final text = result.chunks
            .map((c) => (c['text'] as String? ?? '').trim())
            .where((t) => t.isNotEmpty)
            .join('\n\n');
        if (text.isNotEmpty) {
          parts.add('<domain_checklist mode="${_mode.id}">\n$text\n</domain_checklist>');
        }
      } catch (e) {
        debugPrint('[AgentChat] domain checklist RAG failed: $e');
      }
    }

    _environmentContext = parts.join('\n\n');
    debugPrint(
      '[AgentChat] environment context prepared: ${_environmentContext!.length} chars',
    );
  }

  /// Сохранить финальный отчёт режима research/diagnostics в хранилище.
  Future<void> _persistModeReport(String text) async {
    if (_mode != AgentMode.research && _mode != AgentMode.diagnostics) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    await _researchStore.saveReport(
      widget.profile.id,
      mode: _mode.id,
      text: trimmed,
    );
    debugPrint('[AgentChat] saved ${_mode.id} report (${trimmed.length} chars)');
    await _loadStoredEnvironmentContext();
  }

  IconData _modeIcon(AgentMode mode) {
    switch (mode) {
      case AgentMode.consultant:
        return Icons.chat_bubble_outline;
      case AgentMode.research:
        return Icons.travel_explore;
      case AgentMode.diagnostics:
        return Icons.medical_services_outlined;
    }
  }

  String _modeTitle(AgentMode mode) {
    switch (mode) {
      case AgentMode.consultant:
        return 'Чат';
      case AgentMode.research:
        return 'Исследование среды';
      case AgentMode.diagnostics:
        return 'Диагностика';
    }
  }

  void _onAgentEvent(AgentEvent event) {
    switch (event) {
      case ToolCallEvent():
        _addToolCallMessage(event.toolName, event.arguments);
      case ToolResultEvent():
        _addToolResultMessage(event.toolName, event.stdout, event.stderr, event.exitCode, event.success);
      case HitlRequestEvent():
        _addHitlRequest(event.toolName, event.arguments);
      case FinalAnswerEvent():
        _addFinalAnswer(event.text);
        unawaited(_persistModeReport(event.text));
      case ErrorEvent():
        _addErrorMessage(event.message);
    }
  }

  void _confirmHitl(bool approved) {
    setState(() { _showHitlDialog = false; _hitlArguments = null; });
    if (!approved) _addCancelledMessage();
    // Completing the HITL completer if waiting
    if (_hitlCompleter != null && !_hitlCompleter!.isCompleted) {
      _hitlCompleter!.complete(approved);
      _hitlCompleter = null;
    }
  }

  /// Показать диалог запроса ввода (request_user_input tool).
  /// Возвращает введённое значение пользователя.
  Future<String> _showUserInputDialogWidget({
    required String prompt,
    required String kind,
    required List<String> options,
    required String field,
    String? initialValue,
  }) async {
    String? selectedValue;
    String? customValue = initialValue ?? '';
    final textCtrl = TextEditingController(text: initialValue ?? '');
    final isPassword = kind == 'password';

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            'Требуется параметр: $field',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: MediaQuery.of(ctx).size.width * 0.5,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(prompt, style: const TextStyle(fontSize: 14)),
                const SizedBox(height: 16),
                if (kind == 'single_choice' && options.isNotEmpty) ...[
                  ...options.map((opt) => RadioListTile<String>(
                    title: Text(opt),
                    value: opt,
                    groupValue: selectedValue,
                    onChanged: (v) => setDialogState(() => selectedValue = v),
                  )),
                  const SizedBox(height: 8),
                  Text('Или введите свой ответ:', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                  const SizedBox(height: 4),
                  TextField(
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Свой ответ...',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    onChanged: (v) => setDialogState(() => customValue = v),
                    onSubmitted: (v) {
                      final finalVal = (selectedValue != null && selectedValue!.isNotEmpty)
                          ? selectedValue!
                          : (v.isNotEmpty ? v : '');
                      Navigator.of(ctx).pop(finalVal);
                    },
                  ),
                ] else ...[
                  TextField(
                    controller: textCtrl,
                    autofocus: true,
                    obscureText: isPassword,
                    decoration: InputDecoration(
                      hintText: isPassword ? 'Пароль (без одинарных кавычек)' : prompt,
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    onChanged: (v) => setDialogState(() => customValue = v),
                    onSubmitted: (v) => Navigator.of(ctx).pop(v),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(''),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () {
                final finalVal = kind == 'single_choice' && selectedValue != null && selectedValue!.isNotEmpty
                    ? selectedValue!
                    : (customValue ?? '');
                Navigator.of(ctx).pop(finalVal);
              },
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
    textCtrl.dispose();

    return result ?? '';
  }

  Future<void> _disconnect() async {
    await _sshService?.dispose();
    if (mounted) setState(() { _sshService = null; _connectionState = SshConnectionState.disconnected; _privateKey = null; });
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isEmpty && _attachedFileBytes == null || _isProcessing) return;
    _controller.clear();
    _historyIndex = -1;
    _processQuestion(text);
    // Очищаем прикреплённый файл после отправки (как на главном экране)
    _clearAttachedFile();
  }

  /// Очистить экран (без подтверждения, история остаётся)
  void _clearScreen() {
    _historyIndex = -1;
    setState(() => _messages.clear());
  }

  /// Очистить историю чата (с подтверждением)
  Future<void> _clearHistory() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.clearHistoryConfirmTitle),
            content: Text(l10n.clearHistoryConfirmMessage(widget.profile.label)),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.clearCancel)),
              FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.clearConfirm)),
            ],
          ),
        ) ?? false;
    if (!confirmed) return;
    await _historyStore.clear(_chatId);
    await _researchStore.clear(widget.profile.id);
    _environmentContext = null;
    if (mounted) setState(() => _messages.clear());
  }

  /// Очистить журнал на сервере (с подтверждением, требует SSH)
  Future<void> _clearServerLog() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.clearServerLogConfirmTitle),
            content: Text(l10n.clearServerLogConfirmMessage(widget.profile.host)),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.clearCancel)),
              FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.clearConfirm)),
            ],
          ),
        ) ?? false;
    if (!confirmed) return;

    // Подключаемся если нужно
    if (_sshService == null || _connectionState != SshConnectionState.connected) {
      try {
        final pem = await widget.keyStorage.readPrivateKey(widget.profile.keyId);
        if (pem == null || pem.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.errorKeyNotFound), backgroundColor: Colors.red.shade700),
            );
          }
          return;
        }
        _privateKey = pem;
        _sshService = SshClientService();
        _sshService!.onStateChanged.listen((state) {
          if (mounted) setState(() => _connectionState = state);
        });
        setState(() => _connectionState = SshConnectionState.connecting);
        await _sshService!.connect(
          widget.profile, _privateKey!,
          onUnknownHostKey: _handleUnknownHostKey, onHostKeyMismatch: _handleHostKeyMismatch,
        );
      } on Exception catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('SSH: ${e.toString()}'), backgroundColor: Colors.red.shade700),
          );
        }
        return;
      }
    }

    // Выполняем обнуление файла
    try {
      await _sshService!.runCommand('> \$HOME/.solagent/actions.log');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.clearServerLogSuccess)),
        );
      }
    } on Exception catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.clearServerLogError(e.toString())), backgroundColor: Colors.red.shade700),
        );
      }
    }
  }

  /// Выбрать файл для прикрепления (один файл, те же типы что на главном экране)
  Future<void> _pickFile() async {
    final typeGroup = <XTypeGroup>[
      const XTypeGroup(
        label: 'Documents',
        extensions: ['txt', 'md', 'pdf'],
      ),
    ];

    final file = await openFile(acceptedTypeGroups: typeGroup);
    if (file == null) return;

    final bytes = await file.readAsBytes();
    final ext = file.name.split('.').last.toLowerCase();

    // Определяем MIME-тип
    String mimeType;
    switch (ext) {
      case 'txt':
        mimeType = 'text/plain';
        break;
      case 'md':
        mimeType = 'text/markdown';
        break;
      case 'pdf':
        mimeType = 'application/pdf';
        break;
      default:
        mimeType = 'application/octet-stream';
    }

    try {
      String content;
      if (ext == 'pdf') {
        final document = PdfDocument(inputBytes: bytes);
        final text = PdfTextExtractor(document).extractText();
        document.dispose();
        content = text;
      } else {
        content = String.fromCharCodes(bytes);
      }

      if (content.trim().isEmpty) {
        if (mounted) {
          final l10n = AppLocalizations.of(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${l10n.file_read_error}: empty file'), duration: const Duration(seconds: 2)),
          );
        }
        return;
      }

      setState(() {
        _attachedFileName = file.name;
        _attachedFileBytes = bytes;
        _attachedFileMimeType = mimeType;
      });
    } catch (e) {
      if (mounted) {
          final l10n = AppLocalizations.of(context);
          ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${l10n.file_read_error}: ${e.toString()}'), duration: const Duration(seconds: 3)),
        );
      }
    }
  }

  /// Убрать прикреплённый файл
  void _clearAttachedFile() {
    setState(() {
      _attachedFileName = null;
      _attachedFileBytes = null;
      _attachedFileMimeType = null;
    });
  }

  // === Domain selector (shared with main chat) ===

  Future<Domain?> _getActiveDomain() async {
    final activeStore = ref.read(activeDomainStoreProvider);
    final domainStore = ref.read(domainStoreProvider);
    final activeId = await activeStore.getActiveDomainId();
    if (activeId == null) return null;
    try {
      return await domainStore.getById(activeId);
    } catch (_) {
      return null;
    }
  }

  Future<void> _showDomainSelector() async {
    final activeStore = ref.read(activeDomainStoreProvider);
    final domainStore = ref.read(domainStoreProvider);
    final currentId = await activeStore.getActiveDomainId();
    final domains = await domainStore.loadAll();

    if (!mounted) return;

    final l10n = AppLocalizations.of(context);

    showModalBottomSheet<String>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  l10n.selectDomainTitle,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              if (domains.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    l10n.noDomainsConfigured,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ...domains.map((d) {
                final isActive = d.id == currentId;
                final displayName = d.isNoRag ? l10n.noRagDomainName : d.name;
                return ListTile(
                  leading: CircleAvatar(
                    radius: 14,
                    child: Text(
                      displayName.isNotEmpty ? displayName[0].toUpperCase() : 'D',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  title: Text(displayName),
                  subtitle: Text(d.value, style: theme.textTheme.bodySmall),
                  trailing: isActive
                      ? const Icon(Icons.check_circle, color: Colors.green)
                      : null,
                  selected: isActive,
                  onTap: () => Navigator.pop(ctx, d.id),
                );
              }),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    ).then((selectedId) {
      if (selectedId != null && mounted) {
        activeStore.setActiveDomainId(selectedId);
        // Обновляем reactive state, чтобы ragStatusProvider получил уведомление
        ref.read(activeDomainStateProvider.notifier).state = selectedId;
        setState(() {});
      }
    });
  }

  Widget _buildStatusChip() {
    final l10n = AppLocalizations.of(context);
    late String statusText;
    late IconData statusIcon;
    late Color statusColor;
    switch (_connectionState) {
      case SshConnectionState.connecting:
        statusText = l10n.agentChatConnecting;
        statusIcon = Icons.sync; statusColor = Colors.orange; break;
      case SshConnectionState.connected:
        statusText = l10n.agentChatConnected;
        statusIcon = Icons.check_circle; statusColor = Colors.green; break;
      case SshConnectionState.disconnected:
        statusText = l10n.agentChatDisconnected;
        statusIcon = Icons.cancel; statusColor = Colors.grey; break;
      case SshConnectionState.error:
        statusText = l10n.agentChatError;
        statusIcon = Icons.error; statusColor = Colors.red; break;
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(statusIcon, size: 14, color: statusColor),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          statusText,
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
          style: TextStyle(fontSize: 12, color: statusColor),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final ragState = ref.watch(ragStatusProvider);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.profile.label,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: _buildStatusChip()),
                Flexible(
                  child: FutureBuilder<Domain?>(
                  future: _getActiveDomain(),
                  builder: (ctx, snapshot) {
                    final domain = snapshot.data;
                    final hasDomain = domain != null;
                    final displayName = hasDomain
                        ? (domain.isNoRag ? l10n.noRagDomainName : domain.name)
                        : null;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasDomain) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: InkWell(
                              onTap: _showDomainSelector,
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.public,
                                      size: 10,
                                      color: theme.colorScheme.onPrimaryContainer,
                                    ),
                                    const SizedBox(width: 2),
                                    Flexible(
                                      child: Text(
                                        displayName!,
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                        style: theme.textTheme.labelSmall?.copyWith(
                                          color: theme.colorScheme.onPrimaryContainer,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      Icons.arrow_drop_down,
                                      size: 12,
                                      color: theme.colorScheme.onPrimaryContainer,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (ragState.isNoRag) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.errorContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.signal_cellular_off,
                                    size: 11,
                                    color: theme.colorScheme.onErrorContainer,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    'RAG off',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onErrorContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ] else ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: InkWell(
                              onTap: _showDomainSelector,
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.help_outline,
                                      size: 10,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 2),
                                    Flexible(
                                      child: Text(
                                        l10n.selectDomain,
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                        style: theme.textTheme.labelSmall?.copyWith(
                                          color: theme.colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      Icons.arrow_drop_down,
                                      size: 12,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                  ),
                ),
              ],
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          PopupMenuButton<AgentMode>(
            tooltip: 'Режим работы: ${_modeTitle(_mode)}',
            icon: Icon(_modeIcon(_mode)),
            onSelected: (m) {
              if (m == _mode) return;
              setState(() {
                _mode = m;
                _environmentContext = null;
                _refreshFactsOnNextSend = m == AgentMode.research;
              });
              unawaited(_loadStoredEnvironmentContext());
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Режим: ${_modeTitle(m)}'),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
            itemBuilder: (_) => [
              for (final m in AgentMode.values)
                PopupMenuItem<AgentMode>(
                  value: m,
                  child: Row(
                    children: [
                      Icon(_modeIcon(m), size: 18),
                      const SizedBox(width: 8),
                      Text(_modeTitle(m)),
                      if (m == _mode) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.check, size: 16),
                      ],
                    ],
                  ),
                ),
            ],
          ),
          FutureBuilder<Domain?>(
            future: _getActiveDomain(),
            builder: (ctx, snapshot) {
              final hasDomain = snapshot.hasData && snapshot.data != null;
              return IconButton(
                icon: const Icon(Icons.play_arrow),
                tooltip: l10n.agentInstallTooltip,
                onPressed: (_isProcessing || !hasDomain)
                    ? null
                    : () => context.pushNamed('installer', extra: widget.profile),
              );
            },
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: l10n.clearScreenTooltip,
            onSelected: (v) {
              switch (v) {
                case 'clear_screen': _clearScreen(); break;
                case 'clear_history': _clearHistory(); break;
                case 'clear_log': _clearServerLog(); break;
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'clear_screen', child: Text(l10n.clearScreen)),
              PopupMenuItem(value: 'clear_history', child: Text(l10n.clearHistory)),
              PopupMenuItem(value: 'clear_log', child: Text(l10n.clearServerLog)),
            ],
          ),
          if (_connectionState == SshConnectionState.connected)
            IconButton(icon: const Icon(Icons.exit_to_app), tooltip: l10n.agentChatDisconnectButton, onPressed: _disconnect),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: _messages.isEmpty
                  ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.chat_bubble_outline, size: 64, color: theme.colorScheme.outline),
                      const SizedBox(height: 16),
                      Text(l10n.no_messages, style: TextStyle(color: theme.colorScheme.outline, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text(l10n.start_conversation, style: TextStyle(color: theme.colorScheme.outline.withValues(alpha: 0.6), fontSize: 14)),
                    ]))
                  : ListView.builder(
                      controller: _scrollController, padding: const EdgeInsets.all(12),
                      itemCount: _messages.length,
                      itemBuilder: (context, index) => _buildBubble(_messages[index], theme, l10n, index),
                    ),
        ),
        if (_isProcessing) _buildThinkingBar(theme, l10n),
        if (_attachedFileName != null) _buildFilePreview(l10n, theme),
        _buildInputBar(l10n, theme),
      ]),
      bottomSheet: _showHitlDialog ? _buildHitlBar(l10n) : null,
    );
  }

  Widget _buildBubble(ChatMessage msg, ThemeData theme, AppLocalizations l10n, int idx) {
    final isUser = msg.role == ChatMessageRole.user;
    final bg = msg.type == ChatMessageType.error
        ? theme.colorScheme.errorContainer
        : isUser
            ? theme.colorScheme.primary
            : theme.colorScheme.surfaceContainerHighest;
    final fg = msg.type == ChatMessageType.error
        ? theme.colorScheme.onErrorContainer
        : isUser
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurface;

    return Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(
      mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!isUser) ...[CircleAvatar(radius: 16, backgroundColor: theme.colorScheme.primaryContainer, child: Icon(Icons.smart_toy_outlined, size: 18, color: theme.colorScheme.onPrimaryContainer)), const SizedBox(width: 8)],
        Flexible(child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Tool call — иконка + текст
            if (msg.type == ChatMessageType.toolCall) Row(children: [
              Icon(Icons.build, size: 16, color: theme.colorScheme.secondary),
              const SizedBox(width: 6),
              Flexible(child: SelectableText(msg.content, style: TextStyle(color: fg, fontSize: 13, fontStyle: FontStyle.italic))),
            ])
            // Tool result — иконка + текст + toggle
            else if (msg.type == ChatMessageType.toolResult) Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.check_circle_outline, size: 16, color: theme.colorScheme.secondary),
                const SizedBox(width: 6), Text('Tool result', style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 4),
              SelectableText(msg.content, style: TextStyle(color: fg, fontSize: 12, fontFamily: 'monospace')),
              const SizedBox(height: 4),
              GestureDetector(
                onTap: () => setState(() { _messages[idx] = msg.copyWith(metadata: {...msg.metadata, '_expanded': !(msg.metadata['_expanded'] == true)}); }),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                    msg.metadata['_expanded'] == true ? Icons.expand_less : Icons.expand_more,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    msg.metadata['_expanded'] == true ? l10n.hideDetails : l10n.showDetails,
                    style: TextStyle(color: theme.colorScheme.primary, fontSize: 11),
                  ),
                ]),
              ),
            ])
            // Final answer — метка
            else if (msg.type == ChatMessageType.finalAnswer) Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l10n.agentFinalAnswerLabel, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              SelectableText(msg.content, style: TextStyle(color: fg, fontSize: 15, height: 1.4)),
            ])
            // Ошибка — иконка
            else if (msg.type == ChatMessageType.error) Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.error_outline, size: 16, color: theme.colorScheme.error),
                const SizedBox(width: 6), Text(l10n.agentErrorPrefix, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 4),
              SelectableText(msg.content, style: TextStyle(color: fg, fontSize: 15, height: 1.4)),
            ])
            // Обычное сообщение (user, system)
            else SelectableText(msg.content, style: TextStyle(color: fg, fontSize: 15, height: 1.4)),
            // Копировать для обычных сообщений ассистента
            if (!isUser && msg.type == ChatMessageType.text) ...[
              const SizedBox(height: 6),
              GestureDetector(onTap: () async {
                await Clipboard.setData(ClipboardData(text: msg.content));
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.copied_to_clipboard), duration: const Duration(seconds: 1)));
              }, child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.copy_rounded, size: 14, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 4), Text(l10n.copy, style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant)),
              ])),
            ],
          ]),
        )),
        if (isUser) ...[const SizedBox(width: 8), CircleAvatar(radius: 16, backgroundColor: theme.colorScheme.secondaryContainer, child: Icon(Icons.person_outline, size: 18, color: theme.colorScheme.onSecondaryContainer))],
      ],
    ));
  }

  Widget _buildInputBar(AppLocalizations l10n, ThemeData theme) {
    final hasHistory = _userMessages.isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: theme.colorScheme.surface, boxShadow: [
        BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, -1)),
      ]),
      child: SafeArea(child: Row(children: [
        IconButton(
          icon: const Icon(Icons.attach_file_outlined),
          tooltip: l10n.attach_file,
          onPressed: _isProcessing ? null : _pickFile,
        ),
        // Кнопки навигации по истории (десктоп — слева от TextField)
        if (hasHistory && _isDesktop) ...[
          _buildHistoryButton(theme, Icons.arrow_upward, () => _navigateHistory(-1), _historyIndex > 0),
          const SizedBox(width: 2),
          _buildHistoryButton(theme, Icons.arrow_downward, () => _navigateHistory(1), _historyIndex < _userMessages.length - 1),
          const SizedBox(width: 4),
        ],
        Expanded(child: TextField(
          controller: _controller,
          decoration: InputDecoration(
            hintText: l10n.agentChatInputHint,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            filled: true, fillColor: theme.colorScheme.surfaceContainerHighest,
          ),
          maxLines: null, minLines: 1, textInputAction: TextInputAction.send,
          onSubmitted: (_) => _sendMessage(),
        )),
        // Кнопки навигации по истории (мобильные — справа от TextField)
        if (hasHistory && _isMobile) ...[
          const SizedBox(width: 4),
          _buildHistoryButton(theme, Icons.arrow_upward, () => _navigateHistory(-1), _historyIndex > 0),
          const SizedBox(width: 2),
          _buildHistoryButton(theme, Icons.arrow_downward, () => _navigateHistory(1), _historyIndex < _userMessages.length - 1),
        ],
        const SizedBox(width: 4),
        Material(color: theme.colorScheme.primary, shape: const CircleBorder(), child: IconButton(
          icon: const Icon(Icons.send_rounded, color: Colors.white),
          onPressed: _isProcessing ? null : _sendMessage,
        )),
      ])),
    );
  }

  Widget _buildHistoryButton(ThemeData theme, IconData icon, VoidCallback onPressed, bool enabled) {
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      shape: const CircleBorder(),
      child: IconButton(
        icon: Icon(icon, size: 18, color: enabled ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.outline),
        onPressed: enabled ? onPressed : null,
      ),
    );
  }

  /// Превью прикреплённого файла (как на главном экране)
  Widget _buildFilePreview(AppLocalizations l10n, ThemeData theme) {
    final fileName = _attachedFileName ?? '';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          Row(
            children: [
              Icon(Icons.insert_drive_file, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  fileName,
                  style: TextStyle(fontSize: 13, color: theme.colorScheme.onSurface),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _clearAttachedFile,
            child: Container(
              padding: const EdgeInsets.all(4),
              child: const Icon(Icons.close, size: 16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThinkingBar(ThemeData theme, AppLocalizations l10n) {
    return Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, border: Border(top: BorderSide(color: theme.dividerColor))),
      child: Row(children: [
        SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: theme.colorScheme.primary)),
        const SizedBox(width: 10),
        Text(l10n.thinking, style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 14)),
      ]),
    );
  }

  Widget _buildHitlBar(AppLocalizations l10n) {
    final args = _hitlArguments ?? {};
    final command = (args['command'] as String?) ?? '';
    final displayTitle = l10n.agentHitlTitle;
    final displayCommand = command;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.orange.shade50, border: Border(top: BorderSide(color: Colors.orange.shade200))),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.warning_amber_rounded, color: Colors.orange.shade800),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              displayTitle,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.orange.shade900),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        if (displayCommand.isNotEmpty) ...[
          Text(
            '${l10n.agentHitlCommandLabel} $displayCommand',
            style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: Colors.black87),
          ),
          const SizedBox(height: 4),
        ],
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: () => _confirmHitl(false), child: Text(l10n.agentHitlCancelButton)),
          const SizedBox(width: 8),
          FilledButton(onPressed: () => _confirmHitl(true), child: Text(l10n.agentHitlExecuteButton)),
        ]),
      ]),
    );
  }
}
