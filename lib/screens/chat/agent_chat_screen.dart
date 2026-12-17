import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_selector/file_selector.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:uuid/uuid.dart';

import '../../core/exceptions.dart';
import '../../core/network/api_provider.dart';
import '../../data/active_domain_store.dart';
import '../../data/domain_store.dart';
import '../../data/llm_profile_store.dart';
import '../../data/chat_history_store.dart';
import '../../data/installer_state_store.dart';
import '../../features/chat/backend_service.dart';
import '../../features/chat/chat_service.dart';
import '../../features/settings/settings_provider.dart';
import '../../l10n/l10n.dart';
import '../../models/domain.dart';
import '../../models/llm_profile.dart';
import '../../models/server_profile.dart';
import '../../models/installer_step.dart';
import '../../models/step_status_info.dart';
import '../../ssh/host_key_store.dart';
import '../../ssh/key_storage.dart';
import '../../ssh/ssh_client_service.dart';
import '../../ssh/ssh_errors.dart';
import '../../services/attachment/attachment_factory.dart';
import '../../tools/agent_event.dart';
import '../../tools/agent_provider.dart';
import '../../prompts/agent_prompts.dart';
import '../../features/chat/rag_status_provider.dart';

class AgentChatScreen extends ConsumerStatefulWidget {
  final ServerProfile profile;
  final SshKeyStorage keyStorage;
  final HostKeyStore hostKeyStore;

  const AgentChatScreen({
    super.key,
    required this.profile,
    required this.keyStorage,
    required this.hostKeyStore,
  });

  @override
  ConsumerState<AgentChatScreen> createState() => _AgentChatScreenState();
}

class _AgentChatScreenState extends ConsumerState<AgentChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  late final ChatService _chatService;
  late final ChatHistoryStore _historyStore;
  late final InstallerStateStore _installerStateStore;
  SshClientService? _sshService;
  String? _privateKey;
  SshConnectionState _connectionState = SshConnectionState.disconnected;
  bool _isProcessing = false;
  bool _showHitlDialog = false;
  String? _hitlToolName;
  Map<String, dynamic>? _hitlArguments;
  Completer<bool>? _hitlCompleter; // Для асинхронного ожидания HITL

  /// Installer mode state
  List<InstallerStep> _installerSteps = [];
  Map<int, InstallerStepStatus> _installerStepStatuses = {};
  String? _installerError;
  bool _isInstalling = false; // true when steps are shown and user is executing
  bool _isRoot = false; // determined at start of installer session
  String? _installerBackendUrl; // stored for per-step RAG

  /// Installer per-step data
  Map<int, String> _stepOutputLogs = {}; // accumulated output per step
  Map<int, String?> _stepLlmFixInfo = {}; // LLM fix info per step
  Map<int, bool> _stepOutputCollapsed = {}; // collapsed state per step
  final Map<int, Map<String, int>> _stepRetryCounts = {}; // step → (fixed_command → retry count)

  /// Значения параметров установки (`<domain>`, `<public-ip>`, пароли и т.д.),
  /// введённые пользователем за сессию (в память, не на диск).
  final Map<String, String> _installerParams = {};
  bool _installerCompletionShown = false;

  /// Resume banner state
  bool _hasPendingInstaller = false;

  /// Installer errors (shown in panel)
  bool _hasInstallerErrors = false;
  List<String> _installerErrorMessages = [];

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
    _chatService = ChatService(ref.read(dioProvider));
    _historyStore = ChatHistoryStore();
    _installerStateStore = InstallerStateStore();
    _loadHistory();
    _loadAndConnect();
    _loadPersistedInstallerState();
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

  /// Загрузить сохранённое состояние установки из shared_preferences.
  Future<void> _loadPersistedInstallerState() async {
    final steps = await _installerStateStore.load(_chatId);
    if (steps.isEmpty) {
      setState(() => _hasPendingInstaller = false);
      return;
    }

    // fixing — это временное состояние (LLM работает), не сохраняем
    final hasPending = steps.any(
      (s) => s.status == InstallerStepStatus.pending ||
          s.status == InstallerStepStatus.running ||
          s.status == InstallerStepStatus.failed,
    );

    if (mounted) {
      setState(() {
        _hasPendingInstaller = hasPending;
        if (hasPending) {
          _installerSteps = steps;
          _installerStepStatuses = {};
          _stepOutputLogs = {};
          _stepLlmFixInfo = {};
          _stepOutputCollapsed = {};
          for (final step in steps) {
            _installerStepStatuses[step.step] = step.status;
          }
          _isInstalling = true;
        }
      });
    }
  }

  /// Сохранить текущее состояние установки.
  void _saveInstallerState() {
    // Синхронизируем статусы из Map в модели шагов
    for (final step in _installerSteps) {
      final status = _installerStepStatuses[step.step];
      if (status != null) {
        step.status = status;
      }
    }
    _installerStateStore.save(_chatId, _installerSteps);

    // Если все шаги завершены — очищаем persisted state и показываем финальную справку (клиент XMobile)
    final allDone = _installerSteps.isNotEmpty && _installerSteps.every(
      (s) => s.status == InstallerStepStatus.completed ||
          s.status == InstallerStepStatus.skipped ||
          s.status == InstallerStepStatus.retried,
    );
    if (allDone) {
      _installerStateStore.clear(_chatId);
      if (!_installerCompletionShown) {
        _installerCompletionShown = true;
        _showInstallerCompletionInfo();
      }
    }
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
      _hitlToolName = toolName;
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
    // Also track in installer error list for display in installer panel
    if (_isInstalling) {
      setState(() {
        _hasInstallerErrors = true;
        _installerErrorMessages.add(message);
      });
    }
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

    _addUserMessage(displayText, metadata: metadata);
    setState(() => _isProcessing = true);
    try {
      final backendUrl = domain.backendUrl ?? SettingsNotifier.effectiveBackendUrl;
      final provider = AgentProvider(
        chatService: _chatService,
        sshService: _sshService!,
        profile: profile,
        apiKey: apiKey,
        backendService: BackendService(backendUrl),
        ragEnabled: !ref.read(ragStatusProvider).isNoRag,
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
      case ErrorEvent():
        _addErrorMessage(event.message);
    }
  }

  void _confirmHitl(bool approved) {
    setState(() { _showHitlDialog = false; _hitlToolName = null; _hitlArguments = null; });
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

  static const Map<String, String> _installerParamAliases = {
    'identity-domain': 'domain',
    'password': 'admin-password',
  };

  String _installerParamPrompt(String name) {
    switch (name) {
      case 'domain':
        return 'Identity-домен сервера (например, sip.example.com) — на него настраивается обменник.';
      case 'public-ip':
        return 'Публичный IP-адрес сервера (A-запись identity-домена).';
      case 'private-ip':
        return 'Приватный IP сервера (для lab за NAT; Enter — как public-ip).';
      case 'app-password':
        return 'Придумайте пароль пользователя MySQL xmobile_sip (Admin/приложение).';
      case 'flexisip-password':
        return 'Придумайте пароль пользователя MySQL flexisip.';
      case 'admin-password':
        return 'Придумайте пароль главного администратора (логин admin).';
      case 'catalog':
        return 'Адрес каталога DNS (например, dns.example.com).';
      case 'hash':
        return 'X-Access-Hash каталога (из register-env узла).';
      case 'project-number':
        return 'Номер проекта Firebase (project_number).';
      case 'admin-url':
        return 'URL xmobile-admin (например, https://<domain>:8092).';
      default:
        return 'Значение параметра <$name>.';
    }
  }

  /// Спросить у пользователя параметр установки (или взять из кэша сессии).
  Future<String> _askInstallerParam(String rawName) async {
    final name = _installerParamAliases[rawName] ?? rawName;
    final cached = _installerParams[name];
    if (cached != null && cached.isNotEmpty) return cached;

    String? initial;
    if (name == 'admin-url') {
      final d = _installerParams['domain'];
      if (d != null && d.isNotEmpty) initial = 'https://$d:8092';
    } else if (name == 'private-ip') {
      initial = _installerParams['public-ip'];
    }

    final isPassword = name.contains('password');
    final value = await _showUserInputDialogWidget(
      prompt: _installerParamPrompt(name),
      kind: isPassword ? 'password' : 'text',
      options: const [],
      field: name,
      initialValue: initial,
    );
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw Exception('Параметр <$rawName> не задан');
    }
    _installerParams[name] = trimmed;
    debugPrint('[Installer] param $name=${isPassword ? '***' : trimmed}');
    return trimmed;
  }

  /// Подставить значения плейсхолдеров `<name>` в строку (спрашивая пользователя).
  Future<String> _resolveInstallerPlaceholders(String text) async {
    final matches = RegExp(r'<([a-zA-Z][a-zA-Z0-9_-]*)>').allMatches(text).toList();
    if (matches.isEmpty) return text;
    var result = text;
    final names = matches.map((m) => m.group(1)!).toSet();
    for (final rawName in names) {
      final value = await _askInstallerParam(rawName);
      result = result.replaceAll('<$rawName>', value);
    }
    return result;
  }

  /// Заменить в тексте только уже известные параметры (без вопросов пользователю).
  String _substituteKnownInstallerParams(String text) {
    var result = text;
    for (final entry in _installerParams.entries) {
      result = result.replaceAll('<${entry.key}>', entry.value);
    }
    return result;
  }

  /// Показать в конце установки справку из RAG (клиент XMobile, вход admin).
  Future<void> _showInstallerCompletionInfo() async {
    final backendUrl = _installerBackendUrl;
    if (backendUrl == null) return;
    try {
      final activeStore = ref.read(activeDomainStoreProvider);
      final domainStore = ref.read(domainStoreProvider);
      final activeDomainId = await activeStore.getActiveDomainId();
      Domain? activeDomain;
      if (activeDomainId != null) {
        try {
          activeDomain = await domainStore.getById(activeDomainId);
        } catch (_) {}
      }
      final ragDomain = activeDomain?.value ?? 'flexisip';
      final service = BackendService(backendUrl);
      final res = await service.retrieve(
        domain: ragDomain,
        question: 'client app Android install how to connect domain admin login',
        k: 1,
      );
      final text = res.chunks
          .map((c) => (c['text'] as String? ?? '').trim())
          .where((t) => t.isNotEmpty)
          .join('\n\n---\n\n');
      if (text.isNotEmpty && mounted) {
        _addFinalAnswer(_substituteKnownInstallerParams(text));
      }
    } catch (e) {
      debugPrint('[Installer] completion RAG failed: $e');
    }
  }

  /// Запустить установщик: RAG → LLM извлекает JSON-шаги → UI → SSH execution.
  Future<void> _runInstaller(Domain? domain) async {
    if (domain == null) {
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.selectDomain),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    if (_sshService == null || _connectionState != SshConnectionState.connected) {
      _addErrorMessage(AppLocalizations.of(context).errorConnectionFailed);
      return;
    }

    // Читаем LLM-профиль
    final llmStore = ref.read(llmProfileStoreProvider);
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

    setState(() {
      _isProcessing = true;
      _installerSteps = [];
      _installerStepStatuses = {};
      _installerError = null;
      _hasInstallerErrors = false;
      _installerErrorMessages = [];
      _isInstalling = false;
      _isRoot = false;
      _installerParams.clear();
      _installerCompletionShown = false;
    });

    // Определяем, root ли пользователь
    _isRoot = await _checkRootUser();
    if (!mounted) return;

    try {
      final l10n = AppLocalizations.of(context);
      _addUserMessage(
        l10n.agentInstallStarting(domain.name),
        metadata: {'installer': true},
      );

      // === STEP 1: Retrieve PLAN (k=1 — 00-plan.md, one chunk with all steps) ===
      final backendUrl = domain.backendUrl ?? SettingsNotifier.effectiveBackendUrl;
      _installerBackendUrl = backendUrl;
      final backendService = BackendService(backendUrl);

      // === STEP 0: Справочные данные о домене из RAG (about/welcome) ===
      try {
        final aboutResult = await backendService.retrieve(
          domain: domain.value,
          question: 'about overview what is ${domain.name} purpose links',
          k: 1,
        );
        final aboutText = aboutResult.chunks
            .map((c) => (c['text'] as String? ?? '').trim())
            .where((t) => t.isNotEmpty)
            .join('\n\n---\n\n');
        if (aboutText.isNotEmpty) {
          _addFinalAnswer(aboutText);
        }
      } catch (e) {
        debugPrint('[Installer] about RAG failed: $e');
      }

      final retrieveResult = await backendService.retrieve(
        domain: domain.value,
        question: 'installation plan list of steps',
        k: 1,
      );

      // === STEP 2: Extract step LIST via LLM (no commands) ===
      final chunksText = retrieveResult.chunks
          .map((c) => (c['text'] as String? ?? '').trim())
          .where((t) => t.isNotEmpty)
          .join('\n\n---\n\n');

      final prompt = AgentPrompts.installerPlanPrompt(
        domainName: domain.name,
        domainValue: domain.value,
      ).replaceAll('{chunks}', chunksText);

      // Get preset for the provider
      final preset = builtInPresets.firstWhere(
        (p) => p.id == profile!.providerId,
        orElse: () => builtInPresets.first,
      );

      final chatResponse = await _chatService.sendMessage(
        messages: [
          {'role': 'system', 'content': prompt},
          {'role': 'user', 'content': 'Extract installation steps from the chunks above.'},
        ],
        apiKey: apiKey,
        model: profile.model.isEmpty ? 'gpt-4o' : profile.model,
        baseUrl: preset.baseUrl,
        providerId: profile.providerId,
      );

      // Parse JSON from LLM response
      final jsonResponse = chatResponse.answer.trim();
      String jsonStr = jsonResponse
          .replaceAll('```json\n', '')
          .replaceAll('\n```', '')
          .replaceAll('```', '')
          .trim();

      // Fallback: попытка починить невалидный JSON от LLM
      // Проблемы: неэкранированные кавычки внутри строк, лишние запятые
      try {
        jsonDecode(jsonStr);
      } on Exception {
        // Пытаемся найти и заменить неэкранированные кавычки внутри строк
        // Заменяем " внутри строк на \'
        jsonStr = jsonStr.replaceAllMapped(
          RegExp(r'"([^"]*(?:"[^"]*)*?)":\s*"(.*?)"(?!.*\])'),
          (match) {
            final inner = match.group(1)!;
            final outer = match.group(2)!;
            // Если внутри есть кавычки — экранируем их
            final escaped = outer.replaceAll('"', r'\"');
            return '"$inner": "$escaped"';
          },
        );
        try {
          jsonDecode(jsonStr);
        } on Exception {
          debugPrint('[Installer] JSON parse failed even after fix: $jsonStr');
          jsonStr = jsonResponse; // fallback to original
        }
      }

      final steps = InstallerStep.fromJsonList(
        jsonDecode(jsonStr) as List<dynamic>?,
      );

      // Sort by step number (1, 2, 3…) regardless of LLM/chunks order
      steps.sort((a, b) => a.step.compareTo(b.step));

      if (steps.isEmpty) {
        _addErrorMessage('No installation steps found in knowledge base for "${domain.name}".');
        setState(() { _isProcessing = false; });
        return;
      }

      // Спросить identity-домен (если он нужен в checkCommand) и подставить плейсхолдеры
      for (final step in steps) {
        final cc = step.checkCommand;
        if (cc != null && cc.contains('<domain>')) {
          await _askInstallerParam('domain');
          break;
        }
      }
      for (final step in steps) {
        final cc = step.checkCommand;
        if (cc != null && cc.contains('<')) {
          step.checkCommand = await _resolveInstallerPlaceholders(cc);
        }
      }

      // Initialize statuses
      for (final step in steps) {
        _installerStepStatuses[step.step] = InstallerStepStatus.pending;
      }

      setState(() {
        _installerSteps = steps;
        _isInstalling = true;
        _isProcessing = false;
      });

      // Сохраняем состояние установки
      _saveInstallerState();

      _addFinalAnswer(
        l10n.agentInstallStepsFound(steps.length, domain.name),
      );
    } on Exception catch (e) {
      if (mounted) {
        _addErrorMessage(e.toString().replaceFirst('Exception: ', ''));
        setState(() { _isProcessing = false; });
      }
    }
  }

  /// Выполнить шаг установки через SSH.
  Future<void> _executeInstallerStep(InstallerStep step) async {
    if (_sshService == null || _connectionState != SshConnectionState.connected) {
      return;
    }

    final l10n = AppLocalizations.of(context);

    // Инициализируем лог вывода для шага
    _stepOutputLogs.putIfAbsent(step.step, () => '');
    _stepLlmFixInfo.putIfAbsent(step.step, () => null);
    _stepOutputCollapsed.putIfAbsent(step.step, () => true);

    // === PER-STEP RAG: fetch commands if not yet extracted ===
    if (step.commands.isEmpty && _installerBackendUrl != null) {
      debugPrint('[Installer] Step ${step.step} has no commands, fetching via per-step RAG...');
      try {
        // Get active domain for RAG (use domain VALUE, not step title)
        final activeStore = ref.read(activeDomainStoreProvider);
        final domainStore = ref.read(domainStoreProvider);
        final activeDomainId = await activeStore.getActiveDomainId();
        Domain? activeDomain;
        if (activeDomainId != null) {
          try { activeDomain = await domainStore.getById(activeDomainId); } catch (_) {}
        }
        final ragDomain = activeDomain?.value ?? 'flexisip';

        final perStepService = BackendService(_installerBackendUrl!);
        final perStepResult = await perStepService.retrieve(
          domain: ragDomain,
          question: 'commands for step ${step.step}: ${step.title}',
          k: 4,
        );

        final perChunksText = perStepResult.chunks
            .map((c) => (c['text'] as String? ?? '').trim())
            .where((t) => t.isNotEmpty)
            .join('\n\n---\n\n');

        final commandsPrompt = AgentPrompts.installerCommandsPrompt(
          stepNumber: step.step,
          stepTitle: step.title,
        ).replaceAll('{chunks}', perChunksText);

        // Get preset for the provider
        final llmStore = ref.read(llmProfileStoreProvider);

        if (activeDomainId != null) {
          Domain? domain;
          try { domain = await domainStore.getById(activeDomainId); } catch (_) {}
          if (domain?.llmProfileId != null) {
            LlmProfile? profile;
            try { profile = await llmStore.getById(domain!.llmProfileId!); } catch (_) {}
            if (profile != null) {
              final apiKey = await llmStore.getApiKey(profile.id);
              if (apiKey != null && apiKey.isNotEmpty) {
                final profileProviderId = profile.providerId;
                final preset = builtInPresets.firstWhere(
                  (p) => p.id == profileProviderId,
                  orElse: () => builtInPresets.first,
                );

                final commandsResponse = await _chatService.sendMessage(
                  messages: [
                    {'role': 'system', 'content': commandsPrompt},
                    {'role': 'user', 'content': 'Extract shell commands for this step from the chunks above.'},
                  ],
                  apiKey: apiKey,
                  model: profile.model.isEmpty ? 'gpt-4o' : profile.model,
                  baseUrl: preset.baseUrl,
                  providerId: profile.providerId,
                );

                // Parse JSON
                final jsonStr = commandsResponse.answer
                    .trim()
                    .replaceAll('```json\n', '')
                    .replaceAll('\n```', '')
                    .replaceAll('```', '')
                    .trim();

                try {
                  final commandsData = jsonDecode(jsonStr) as Map<String, dynamic>;
                  final commandsRaw = commandsData['commands'];
                  if (commandsRaw is List) {
                    final extractedCommands = commandsRaw.whereType<String>().toList();
                    if (extractedCommands.isNotEmpty) {
                      debugPrint('[Installer] Step ${step.step} fetched ${extractedCommands.length} commands via per-step RAG');
                      setState(() {
                        // Обновляем команды шага в списке
                        final idx = _installerSteps.indexWhere((s) => s.step == step.step);
                        if (idx >= 0) {
                          _installerSteps[idx] = InstallerStep(
                            id: step.id,
                            step: step.step,
                            title: step.title,
                            commands: extractedCommands,
                            requiresRoot: step.requiresRoot,
                            checkCommand: step.checkCommand,
                          );
                        }
                      });
                      // Используем извлечённые команды
                      step.commands = extractedCommands;
                    }
                  }
                } on Exception catch (e) {
                  debugPrint('[Installer] Step ${step.step} per-step RAG JSON parse failed: $e');
                }
              }
            }
          }
        }
      } on Exception catch (e) {
        debugPrint('[Installer] Step ${step.step} per-step RAG failed: $e');
        // RAG failed — no commands, mark step as failed with error message
        if (mounted) {
          setState(() {
            _installerStepStatuses[step.step] = InstallerStepStatus.failed;
            _installerError = 'Per-step RAG failed: ${e.toString().replaceFirst('Exception: ', '')}';
          });
          _saveInstallerState();
          _addErrorMessage('Step ${step.step} "${step.title}": failed to extract commands (RAG error: ${e.toString().replaceFirst('Exception: ', '')})');
        }
        return;
      }
    }

    // === No commands and no RAG — nothing to execute ===
    if (step.commands.isEmpty) {
      debugPrint('[Installer] Step ${step.step} has no commands — skipping');
      if (mounted) {
        setState(() {
          _installerStepStatuses[step.step] = InstallerStepStatus.skipped;
        });
        _saveInstallerState();
      }
      return;
    }

    // === Pre-check: checkCommand ===
    if (step.checkCommand != null && step.checkCommand!.isNotEmpty) {
      String checkCmd;
      try {
        checkCmd = await _resolveInstallerPlaceholders(step.checkCommand!);
      } on Exception catch (e) {
        if (mounted) {
          setState(() {
            _installerStepStatuses[step.step] = InstallerStepStatus.failed;
            _installerError = e.toString().replaceFirst('Exception: ', '');
          });
          _saveInstallerState();
          _addErrorMessage('Step ${step.step}: ${e.toString().replaceFirst('Exception: ', '')}');
        }
        return;
      }
      debugPrint('[Installer] Step ${step.step} check: command=$checkCmd');

      setState(() {
        _installerStepStatuses[step.step] = InstallerStepStatus.running;
      });
      _saveInstallerState();

      try {
        final checkResult = await _sshService!.runCommand(checkCmd);
        final skipped = checkResult.exitCode == 0;

        debugPrint(
          '[Installer] Step ${step.step} check: exitCode=${checkResult.exitCode}, skip=$skipped',
        );

        if (mounted) {
          if (skipped) {
            setState(() {
              _installerStepStatuses[step.step] = InstallerStepStatus.skipped;
            });
            _saveInstallerState();
            _addFinalAnswer(
              l10n.agentInstallStepSkippedAlreadyInstalled(
                step.step,
                step.title,
              ),
            );
            return;
          }
        }
      } on Exception catch (e) {
        debugPrint(
          '[Installer] Step ${step.step} check failed: $e — proceeding with commands',
        );
        // Check command failed — proceed with installation
      }
    }

    setState(() {
      _installerStepStatuses[step.step] = InstallerStepStatus.running;
    });
    _saveInstallerState();

    _addToolCallMessage(
      'install_step_${step.step}',
      {'title': step.title, 'commands': step.commands},
    );

    for (final rawCommand in step.commands) {
      if (!mounted) return;

      // Подставляем параметры пользователя (<domain>, <password>, ...)
      // rawCommand в step.commands остаётся с плейсхолдерами (не сохраняем пароли в prefs).
      String command;
      try {
        command = await _resolveInstallerPlaceholders(rawCommand);
      } on Exception catch (e) {
        if (mounted) {
          setState(() {
            _installerStepStatuses[step.step] = InstallerStepStatus.failed;
            _installerError = e.toString().replaceFirst('Exception: ', '');
          });
          _saveInstallerState();
          _addErrorMessage('Step ${step.step}: ${e.toString().replaceFirst('Exception: ', '')}');
        }
        return;
      }

      // Проверяем, опасная ли команда
      final isDangerous = _isDangerousCommand(command);

      if (isDangerous) {
        // HITL для опасных команд
        setState(() {
          _showHitlDialog = true;
          _hitlToolName = 'install_step_${step.step}';
          _hitlArguments = {'command': command, 'step': step.step};
        });

        // Ждём подтверждения через диалог
        final approved = await _waitForHitlConfirmation();

        setState(() {
          _showHitlDialog = false;
          _hitlToolName = null;
          _hitlArguments = null;
        });

        if (!approved && mounted) {
          _addCancelledMessage();
          setState(() {
            _installerStepStatuses[step.step] = InstallerStepStatus.failed;
          });
          _saveInstallerState();
          return;
        }
      }

      // Адаптируем команду: добавляем sudo если не root
      final effectiveCommand = _prefixWithSudoIfNeeded(command);

      // Выполняем команду через SSH
      try {
        final result = await _sshService!.runCommand(effectiveCommand);
        final success = result.exitCode == 0;

        // Накапливаем вывод в лог шага
        final logEntry =
            'Command: $effectiveCommand\nexitCode: ${result.exitCode}\n${result.stdout}${result.stderr}';
        setState(() {
          _stepOutputLogs[step.step] = '${_stepOutputLogs[step.step]!}\n$logEntry';
        });

        if (!success && mounted) {
          setState(() {
            _installerStepStatuses[step.step] = InstallerStepStatus.failed;
            _installerError = 'Command failed: $command\n${result.stdout}${result.stderr}';
          });
          _saveInstallerState();
          // Запрашиваем LLM для исправления (передаём raw-команду с плейсхолдерами)
          await _handleInstallerStepFailure(
            step: step,
            command: rawCommand,
            exitCode: result.exitCode,
            output: '${result.stdout}${result.stderr}',
          );
          return;
        }
      } on Exception catch (e) {
        setState(() {
          _stepOutputLogs[step.step] =
              '${_stepOutputLogs[step.step]!}\nException: $e';
        });

        if (mounted) {
          setState(() {
            _installerStepStatuses[step.step] = InstallerStepStatus.failed;
            _installerError = e.toString();
          });
          _saveInstallerState();
          // Запрашиваем LLM для исправления (передаём raw-команду с плейсхолдерами)
          await _handleInstallerStepFailure(
            step: step,
            command: rawCommand,
            exitCode: -1,
            output: e.toString(),
          );
        }
        return;
      }
    }

    // Все команды шага выполнены успешно
    if (mounted) {
      setState(() {
        _installerStepStatuses[step.step] = InstallerStepStatus.completed;
      });
      _saveInstallerState();
      _addFinalAnswer(
        l10n.agentInstallStepCompleted(step.step, step.title),
      );
    }
  }

  /// Ждать подтверждения HITL (возвращает true если пользователь нажал "Выполнить").
  Future<bool> _waitForHitlConfirmation() async {
    _hitlCompleter = Completer<bool>();
    return _hitlCompleter!.future;
  }

  /// Проверить, опасная ли команда.
  bool _isDangerousCommand(String command) {
    final lower = command.toLowerCase();
    return lower.contains('write_file') ||
        lower.contains('systemctl_restart') ||
        lower.contains('systemctl stop') ||
        lower.contains('systemctl disable') ||
        lower.contains('rm -rf') ||
        lower.contains('dd if=') ||
        lower.contains('> /dev/');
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

  /// Обработка неудачного шага: LLM анализирует и предлагает исправление.
  Future<void> _handleInstallerStepFailure({
    required InstallerStep step,
    required String command,
    required int? exitCode,
    required String output,
  }) async {
    if (!mounted) return;

    final truncatedOutput = output.length > 200 ? '${output.substring(0, 200)}...' : output;

    // Показываем статус "LLM исправляет"
    setState(() {
      _installerStepStatuses[step.step] = InstallerStepStatus.fixing;
    });
    _saveInstallerState();

    debugPrint('[Installer] Step failed, asking LLM for fix: command=$command, exitCode=$exitCode, output(first 200)=$truncatedOutput');

    // === Retry limit check: max 3 total retries, or 2 with the same fixed_command ===
    final retryCounts = _stepRetryCounts[step.step] ?? {};

    // Check: same command used 2+ times = LLM is stuck in a loop
    final sameCommandLimit = 2;
    for (final entry in retryCounts.entries) {
      if (entry.value >= sameCommandLimit) {
        debugPrint(
          '[Installer] Step ${step.step} same-command limit reached: '
          '${entry.value} retries with "${entry.key}"',
        );
        if (mounted) {
          setState(() {
            _installerStepStatuses[step.step] = InstallerStepStatus.failed;
            _installerError =
                'LLM fix loop: same command retried $sameCommandLimit times without success';
          });
          _saveInstallerState();
          _stepLlmFixInfo[step.step] =
              'action=stop, reason=LLM fix loop (same command x$sameCommandLimit)';
          _addErrorMessage(
            'LLM fix loop: the same command failed $sameCommandLimit times. '
            'The issue is likely environmental (e.g. containerd storage driver, '
            'disk space, permissions). Please fix manually.',
          );
        }
        return;
      }
    }

    // Check: total retries exhausted
    final totalRetries = retryCounts.values.fold<int>(0, (sum, count) => sum + count);
    if (totalRetries >= 3) {
      debugPrint('[Installer] Step ${step.step} total retry limit reached (3)');
      if (mounted) {
        setState(() {
          _installerStepStatuses[step.step] = InstallerStepStatus.failed;
          _installerError = 'LLM fix loop: 3 total retries exhausted without success';
        });
        _saveInstallerState();
        _stepLlmFixInfo[step.step] = 'action=stop, reason=3 total retries exhausted';
        _addErrorMessage(
          'LLM fix loop: 3 total retries exhausted. Please fix manually.',
        );
      }
      return;
    }

    // Читаем LLM-профиль
    final activeStore = ref.read(activeDomainStoreProvider);
    final domainStore = ref.read(domainStoreProvider);
    final llmStore = ref.read(llmProfileStoreProvider);

    final activeDomainId = await activeStore.getActiveDomainId();
    if (activeDomainId == null) {
      debugPrint('[Installer] No active domain for LLM fix');
      return;
    }

    Domain? domain;
    try {
      domain = await domainStore.getById(activeDomainId);
    } catch (_) {
      domain = null;
    }
    if (domain == null) {
      debugPrint('[Installer] No domain found for LLM fix');
      return;
    }

    if (domain.llmProfileId == null) {
      debugPrint('[Installer] No LLM profile for fix');
      return;
    }

    LlmProfile? profile;
    try {
      profile = await llmStore.getById(domain.llmProfileId!);
    } catch (_) {
      profile = null;
    }
    if (profile == null) {
      debugPrint('[Installer] No LLM profile loaded for fix');
      return;
    }

    final apiKey = await llmStore.getApiKey(profile.id);
    if (apiKey == null || apiKey.trim().isEmpty) {
      debugPrint('[Installer] No API key for LLM fix (step=${step.step})');
      return;
    }

    // Собираем предыдущие команды для передачи в промпт
    final previousCommands = retryCounts.entries
        .where((e) => e.value > 0)
        .map((e) => e.key)
        .toList();

    // Формируем промпт
    final fixPrompt = AgentPrompts.installerFixPrompt(
      command: command,
      exitCode: exitCode,
      output: output,
      previousCommands: previousCommands,
    );

    // Get preset for the provider
    final preset = builtInPresets.firstWhere(
      (p) => p.id == profile!.providerId,
      orElse: () => builtInPresets.first,
    );

    try {
      final chatResponse = await _chatService.sendMessage(
        messages: [
          {'role': 'system', 'content': fixPrompt},
          {'role': 'user', 'content': 'Analyze the error and suggest a fix.'},
        ],
        apiKey: apiKey,
        model: profile.model.isEmpty ? 'gpt-4o' : profile.model,
        baseUrl: preset.baseUrl,
        providerId: profile.providerId,
      );

      // Парсим JSON из ответа LLM
      final jsonResponse = chatResponse.answer.trim();
      String jsonStr = jsonResponse
          .replaceAll('```json\n', '')
          .replaceAll('\n```', '')
          .replaceAll('```', '')
          .trim();

      Map<String, dynamic> fixData;
      try {
        fixData = jsonDecode(jsonStr) as Map<String, dynamic>;
      } on Exception {
        debugPrint('[Installer] JSON parse failed for LLM fix response: $jsonStr');
        if (mounted) {
          setState(() {
            _installerStepStatuses[step.step] = InstallerStepStatus.failed;
          });
          _saveInstallerState();
          _addErrorMessage('LLM returned invalid fix response');
        }
        return;
      }

      final action = (fixData['action'] as String?)?.toLowerCase() ?? '';
      final fixedCommand = (fixData['fixed_command'] as String?) ?? '';
      final reason = (fixData['reason'] as String?) ?? 'No reason provided';

      debugPrint('[Installer] LLM fix decision: action=$action, fixed_command=$fixedCommand, reason=$reason');

      if (!mounted) return;

      // Записываем инфо об LLM fix в лог шага
      setState(() {
        _stepLlmFixInfo[step.step] = 'action=$action, command=$fixedCommand, reason=$reason';
      });

      // Выполняем решение
      await _executeLlmFixDecision(
        action: action,
        fixedCommand: fixedCommand,
        reason: reason,
        step: step,
        originalCommand: command,
      );
    } on Exception catch (e) {
      debugPrint('[Installer] LLM fix call failed: $e');
      if (mounted) {
        setState(() {
          _installerStepStatuses[step.step] = InstallerStepStatus.failed;
        });
        _saveInstallerState();
        _addErrorMessage('Failed to get LLM fix: ${e.toString().replaceFirst('Exception: ', '')}');
      }
    }
  }

  /// Выполнить решение LLM: retry/skip/stop.
  Future<void> _executeLlmFixDecision({
    required String action,
    required String fixedCommand,
    required String reason,
    required InstallerStep step,
    required String originalCommand,
  }) async {
    if (!mounted) return;

    final l10n = AppLocalizations.of(context);

    switch (action) {
      case 'retry':
        if (fixedCommand.isEmpty) {
          debugPrint('[Installer] retry action but fixed_command is empty, skipping');
          setState(() {
            _installerStepStatuses[step.step] = InstallerStepStatus.skipped;
          });
          _saveInstallerState();
          _stepLlmFixInfo[step.step] = 'action=retry, reason=$reason (no fixed command)';
          _addFinalAnswer('$reason (skipped: no fixed command provided)');
          return;
        }

        // Track retry count for this fixed_command
        // Reset counter for other commands when a new fixed_command is proposed
        _stepRetryCounts.putIfAbsent(step.step, () => {});
        final prevCommands = _stepRetryCounts[step.step]!;
        final isNewCommand = !prevCommands.containsKey(fixedCommand) || prevCommands[fixedCommand] == 0;
        if (isNewCommand) {
          // Reset all counters when LLM proposes a different command
          for (final key in prevCommands.keys) {
            prevCommands[key] = 0;
          }
          debugPrint('[Installer] Step ${step.step} LLM proposed NEW command');
        } else {
          final existingCount = prevCommands[fixedCommand]!;
          debugPrint(
            '[Installer] Step ${step.step} LLM proposed SAME command again '
            '(retry #${existingCount + 1} of "$fixedCommand")',
          );
        }
        final currentRetryCount = (prevCommands[fixedCommand] ?? 0) + 1;
        prevCommands[fixedCommand] = currentRetryCount;

        String effectiveFixedCommand;
        try {
          effectiveFixedCommand = await _resolveInstallerPlaceholders(fixedCommand);
        } on Exception catch (e) {
          if (mounted) {
            setState(() {
              _installerStepStatuses[step.step] = InstallerStepStatus.failed;
              _installerError = e.toString().replaceFirst('Exception: ', '');
            });
            _saveInstallerState();
            _addErrorMessage('Step ${step.step}: ${e.toString().replaceFirst('Exception: ', '')}');
          }
          return;
        }
        debugPrint('[Installer] Retrying with fixed command: $fixedCommand');
        _addFinalAnswer('LLM suggests retry with fixed command:\n```\n$fixedCommand\n```');

        // Показываем "LLM исправляет" перед выполнением
        setState(() {
          _installerStepStatuses[step.step] = InstallerStepStatus.fixing;
        });
        _saveInstallerState();

        // Выполняем исправленную команду
        try {
          final result = await _sshService!.runCommand(effectiveFixedCommand);
          final success = result.exitCode == 0;

          // Накапливаем вывод retry в лог
          final logEntry =
              'LLM retry: $effectiveFixedCommand\nexitCode: ${result.exitCode}\n${result.stdout}${result.stderr}';
          setState(() {
            _stepOutputLogs[step.step] = '${_stepOutputLogs[step.step]!}\n$logEntry';
          });

          if (!success && mounted) {
            debugPrint(
              '[Installer] Retry failed (exitCode=${result.exitCode}), re-asking LLM for step ${step.step}',
            );
            setState(() {
              _installerStepStatuses[step.step] = InstallerStepStatus.failed;
              _installerError = 'Retry failed: $effectiveFixedCommand\n${result.stdout}${result.stderr}';
            });
            _saveInstallerState();
            // Re-ask LLM for another fix attempt (retry limit check is inside _handleInstallerStepFailure)
            await _handleInstallerStepFailure(
              step: step,
              command: fixedCommand,
              exitCode: result.exitCode,
              output: '${result.stdout}${result.stderr}',
            );
            return;
          } else if (!success) {
            debugPrint(
              '[Installer] Retry failed (exitCode=${result.exitCode}) but mounted=false, skipping LLM re-ask for step ${step.step}',
            );
          } else if (mounted) {
            // Успешный retry — статус retried
            setState(() {
              _installerStepStatuses[step.step] = InstallerStepStatus.retried;
            });
            _saveInstallerState();
            _stepLlmFixInfo[step.step] = 'action=retry, fixed_command=$fixedCommand, reason=$reason';
            _addFinalAnswer(
              l10n.agentInstallStepSkippedAlreadyInstalled(
                step.step,
                '${l10n.agentInstallStatusRetried}: $effectiveFixedCommand',
              ),
            );
          }
        } on Exception catch (e) {
          debugPrint('[Installer] Retry exception for step ${step.step}: $e');
          if (mounted) {
            setState(() {
              _installerStepStatuses[step.step] = InstallerStepStatus.failed;
              _installerError = 'Retry exception: $e';
            });
            _saveInstallerState();
            _stepLlmFixInfo[step.step] = 'action=retry, exception=$e';
            // Re-ask LLM about the exception (same as command failure)
            await _handleInstallerStepFailure(
              step: step,
              command: fixedCommand,
              exitCode: -1,
              output: 'Retry exception: $e',
            );
          }
        }
        break;

      case 'skip':
        debugPrint('[Installer] Skipping step: $reason');
        setState(() {
          _installerStepStatuses[step.step] = InstallerStepStatus.skipped;
        });
        _saveInstallerState();
        _stepLlmFixInfo[step.step] = 'action=skip, reason=$reason';
        _addFinalAnswer(l10n.agentInstallSkippedReason(reason));
        break;

      case 'stop':
        debugPrint('[Installer] Stopping installer: $reason');
        setState(() {
          _installerStepStatuses[step.step] = InstallerStepStatus.failed;
          _isInstalling = false;
        });
        _saveInstallerState();
        _stepLlmFixInfo[step.step] = 'action=stop, reason=$reason';
        _addErrorMessage(l10n.agentInstallStoppedReason(reason));
        break;

      default:
        debugPrint('[Installer] Unknown action from LLM: $action');
        if (mounted) {
          setState(() {
            _installerStepStatuses[step.step] = InstallerStepStatus.failed;
          });
          _saveInstallerState();
          _addErrorMessage('LLM returned unknown action: $action');
        }
        break;
    }
  }

  /// Проверить, запущен ли пользователь под root.
  Future<bool> _checkRootUser() async {
    try {
      final result = await _sshService!.runCommand('whoami');
      return result.stdout.trim() == 'root';
    } on Exception {
      return false;
    }
  }

  /// Добавить sudo к команде если пользователь не root.
  String _prefixWithSudoIfNeeded(String command) {
    if (_isRoot) return command;
    // Команды, которым нужен sudo
    final sudoCommands = ['apt', 'systemctl', 'tee', 'chmod', 'chown',
      'useradd', 'usermod', 'groupadd', 'modprobe', 'insmod', 'rmmod',
      'depmod', 'mkfs', 'fdisk', 'parted', 'mount', 'umount', 'modinfo',
      'sysctl', 'ip', 'ifconfig', 'iptables', 'nft', 'fwupd', 'dnf',
      'yum', 'rpm', 'pacman', 'zypper', 'apk', 'update-alternatives',
      'losetup', 'dd', 'mkswap', 'swapon', 'swapoff'];
    final trimmed = command.trim();
    for (final cmd in sudoCommands) {
      if (trimmed.startsWith('$cmd ') || trimmed == cmd) {
        // Проверяем, нет ли уже sudo
        if (!trimmed.startsWith('sudo ') && !trimmed.startsWith('sudo\t')) {
          return 'sudo $command';
        }
        break;
      }
    }
    // Если команда уже начинается с sudo — не добавляем
    return command;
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
      Text(statusText, style: TextStyle(fontSize: 12, color: statusColor)),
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
                _buildStatusChip(),
                FutureBuilder<Domain?>(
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
              ],
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          FutureBuilder<Domain?>(
            future: _getActiveDomain(),
            builder: (ctx, snapshot) {
              final hasDomain = snapshot.hasData && snapshot.data != null;
              return IconButton(
                icon: const Icon(Icons.play_arrow),
                tooltip: l10n.agentInstallTooltip,
                onPressed: (_isProcessing || !hasDomain)
                    ? null
                    : () => _runInstaller(snapshot.data!),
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
          child: _isInstalling
              ? _buildInstallerPanel(theme, l10n)
              : _messages.isEmpty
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
        if (_hasPendingInstaller && !_isInstalling) _buildResumeBanner(theme, l10n),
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
    final toolName = _hitlToolName ?? '';
    final args = _hitlArguments ?? {};
    final command = (args['command'] as String?) ?? '';
    final stepNum = args['step'];

    // Для installer-шагов: показать название шага вместо "install_step_N"
    String displayTitle = l10n.agentHitlTitle;
    String displayCommand = command;
    if (toolName.startsWith('install_step_')) {
      final stepIdx = int.tryParse(toolName.replaceFirst('install_step_', ''));
      if (stepIdx != null) {
        final step = _installerSteps.firstWhere(
          (s) => s.step == stepIdx,
          orElse: () => InstallerStep(step: stepIdx, title: toolName, commands: []),
        );
        displayTitle = '${l10n.agentHitlTitle} — ${step.title}';
      }
    }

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
        if (stepNum != null) ...[
          Text(
            '${l10n.agentHitlStepLabel} $stepNum',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Colors.orange.shade800),
          ),
          const SizedBox(height: 4),
        ],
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

  /// Баннер для продолжения незавершённой установки.
  Widget _buildResumeBanner(ThemeData theme, AppLocalizations l10n) {
    final pendingCount = _installerSteps.where(
      (s) => s.status == InstallerStepStatus.pending ||
          s.status == InstallerStepStatus.failed,
    ).length;

    final containerColor = theme.colorScheme.surfaceContainerHighest;
    final onContainerColor = theme.colorScheme.onSurfaceVariant;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: containerColor,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(children: [
        Icon(Icons.history, size: 20, color: onContainerColor),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            l10n.agentInstallResumeBanner(pendingCount),
            style: TextStyle(fontSize: 13, color: onContainerColor),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.tonalIcon(
          onPressed: () {
            setState(() {
              _isInstalling = true;
              _hasPendingInstaller = false;
            });
          },
          icon: const Icon(Icons.play_arrow, size: 16),
          label: Text(l10n.agentInstallResume),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 32)),
        ),
        const SizedBox(width: 4),
        TextButton.icon(
          onPressed: () {
            _installerStateStore.clear(_chatId);
            setState(() {
              _installerSteps = [];
              _installerStepStatuses = {};
              _hasPendingInstaller = false;
            });
          },
          icon: const Icon(Icons.delete_outline, size: 16),
          label: Text(l10n.agentInstallClear),
          style: TextButton.styleFrom(minimumSize: const Size(0, 32)),
        ),
      ]),
    );
  }

  // === Helpers для статусов шага ===

  /// Информация о статусе: цвет, иконка, текст
  StepStatusInfo _stepStatusInfo(
    InstallerStepStatus status,
    ThemeData theme,
    AppLocalizations l10n,
    String? llmFixInfo,
  ) {
    switch (status) {
      case InstallerStepStatus.pending:
        return StepStatusInfo(
          color: theme.colorScheme.surfaceContainerHighest,
          icon: Icons.circle_outlined,
          text: '#${status.name}',
          isDone: false,
        );
      case InstallerStepStatus.running:
        return StepStatusInfo(
          color: theme.colorScheme.primary,
          icon: Icons.sync,
          text: l10n.agentInstallStatusCompleted,
          isDone: false,
        );
      case InstallerStepStatus.completed:
        return StepStatusInfo(
          color: Colors.green,
          icon: Icons.check,
          text: l10n.agentInstallStatusCompleted,
          isDone: true,
        );
      case InstallerStepStatus.failed:
        return StepStatusInfo(
          color: Colors.red,
          icon: Icons.error,
          text: l10n.agentInstallStatusFailed,
          isDone: false,
        );
      case InstallerStepStatus.skipped:
        return StepStatusInfo(
          color: Colors.amber,
          icon: Icons.skip_next,
          text: l10n.agentInstallStatusSkipped,
          isDone: true,
        );
      case InstallerStepStatus.fixing:
        return StepStatusInfo(
          color: Colors.orange,
          icon: Icons.autorenew,
          text: l10n.agentInstallStatusFixing,
          isDone: false,
        );
      case InstallerStepStatus.retried:
        return StepStatusInfo(
          color: Colors.green,
          icon: Icons.refresh_rounded,
          text: l10n.agentInstallStatusRetried,
          isDone: true,
        );
    }
  }

  /// Вывод команд: monospace, горизонтальный скролл, сворачивание
  Widget _buildCommandOutput(String output, ThemeData theme, AppLocalizations l10n, int stepIdx) {
    if (output.isEmpty) return const SizedBox.shrink();

    final lines = output.split('\n');
    final isCollapsed = _stepOutputCollapsed[stepIdx] ?? true;
    final maxLines = 20;
    final displayLines = isCollapsed ? lines.take(maxLines).toList() : lines;
    final isTruncated = lines.length > maxLines;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.code, size: 14, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          l10n.agentInstallOutputLabel,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurfaceVariant),
        ),
      ]),
      const SizedBox(height: 4),
      Container(
        width: double.infinity,
        constraints: BoxConstraints(maxHeight: isCollapsed ? 200 : double.infinity),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SingleChildScrollView(
            scrollDirection: Axis.vertical,
            child: SelectableText(
              displayLines.join('\n'),
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                height: 1.3,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
      if (isTruncated) ...[
        const SizedBox(height: 4),
        GestureDetector(
          onTap: () => setState(() => _stepOutputCollapsed[stepIdx] = !isCollapsed),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isCollapsed ? Icons.expand_more : Icons.expand_less,
                size: 14,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 2),
              Text(
                isCollapsed ? l10n.agentInstallShowAll : l10n.agentInstallCollapse,
                style: TextStyle(fontSize: 11, color: theme.colorScheme.primary, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 2),
              Text(
                '(${lines.length} строк)',
                style: TextStyle(fontSize: 10, color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    ]);
  }

  /// Лог шага: команды + LLM fix info
  Widget _buildStepLog(String? llmFixInfo, ThemeData theme, AppLocalizations l10n) {
    if (llmFixInfo == null || llmFixInfo.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.tertiary.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.lightbulb_outline, size: 14, color: theme.colorScheme.tertiary),
          const SizedBox(width: 4),
          Text(
            l10n.agentInstallLogLabel,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.tertiary),
          ),
        ]),
        const SizedBox(height: 4),
        SelectableText(
          llmFixInfo,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 10,
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.3,
          ),
        ),
      ]),
    );
  }

  /// Панель installer-режима: список шагов с карточками.
  Widget _buildInstallerPanel(ThemeData theme, AppLocalizations l10n) {
    return Column(children: [
      // Заголовок
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer,
          border: Border(bottom: BorderSide(color: theme.dividerColor)),
        ),
        child: Row(children: [
          Icon(Icons.install_desktop, color: theme.colorScheme.onPrimaryContainer),
          const SizedBox(width: 8),
          Text(
            l10n.agentInstallTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          const Spacer(),
          TextButton(
            onPressed: () async {
              await _installerStateStore.clear(_chatId);
              setState(() {
                _isInstalling = false;
                _installerSteps = [];
                _installerStepStatuses = {};
                _stepOutputLogs = {};
                _stepLlmFixInfo = {};
                _stepOutputCollapsed = {};
                _installerError = null;
                _hasPendingInstaller = false;
                _hasInstallerErrors = false;
                _installerErrorMessages = [];
              });
            },
            child: Text(l10n.agentInstallExit, style: TextStyle(color: theme.colorScheme.onPrimaryContainer)),
          ),
        ]),
      ),
      // Прогресс-бар
      if (_installerSteps.isNotEmpty)
        LinearProgressIndicator(
          value: _installerSteps.isEmpty
              ? 0
              : _installerSteps.where((s) =>
                  _installerStepStatuses[s.step] == InstallerStepStatus.completed ||
                  _installerStepStatuses[s.step] == InstallerStepStatus.skipped ||
                  _installerStepStatuses[s.step] == InstallerStepStatus.failed ||
                  _installerStepStatuses[s.step] == InstallerStepStatus.retried
                ).length /
                  _installerSteps.length,
          minHeight: 4,
        ),
      // Ошибки RAG/LLM (показываем в панели установки)
      if (_hasInstallerErrors) ...[
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.error_outline, size: 16, color: theme.colorScheme.error),
              const SizedBox(width: 6),
              Text('Ошибки', style: TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.bold, fontSize: 13)),
            ]),
            const SizedBox(height: 6),
            ..._installerErrorMessages.map((msg) => Padding(
              padding: const EdgeInsets.only(bottom: 4, left: 22),
              child: Text(msg, style: TextStyle(color: theme.colorScheme.error, fontSize: 12, fontFamily: 'monospace')),
            )),
          ]),
        ),
        const SizedBox(height: 8),
      ],
      // Список шагов
      Expanded(
        child: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: _installerSteps.length,
          itemBuilder: (context, index) {
            final step = _installerSteps[index];
            final status = _installerStepStatuses[step.step] ?? InstallerStepStatus.pending;
            final info = _stepStatusInfo(status, theme, l10n, _stepLlmFixInfo[step.step]);
            final outputLog = _stepOutputLogs[step.step] ?? '';
            final llmFixInfo = _stepLlmFixInfo[step.step];
            final isRunning = status == InstallerStepStatus.running;
            final isFixing = status == InstallerStepStatus.fixing;
            final isDone = info.isDone;

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                elevation: isRunning || isFixing ? 4 : 1,
                color: isRunning
                    ? theme.colorScheme.primaryContainer.withValues(alpha: 0.3)
                    : isFixing
                        ? theme.colorScheme.tertiaryContainer.withValues(alpha: 0.3)
                        : status == InstallerStepStatus.failed
                            ? theme.colorScheme.errorContainer
                            : status == InstallerStepStatus.completed || status == InstallerStepStatus.retried
                                ? theme.colorScheme.surfaceContainerHighest
                                : status == InstallerStepStatus.skipped
                                    ? theme.colorScheme.tertiaryContainer.withValues(alpha: 0.15)
                                    : null,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    // Заголовок шага: иконка + название + статус
                    Row(children: [
                      // Иконка статуса
                      CircleAvatar(
                        radius: 12,
                        backgroundColor: info.color,
                        child: isRunning
                            ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : isFixing
                                ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : Icon(info.icon, size: 14, color: Colors.white),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(
                            step.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              decoration: isDone ? TextDecoration.lineThrough : null,
                              decorationColor: isDone ? theme.colorScheme.onSurface : null,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(children: [
                            Icon(info.icon, size: 10, color: info.color),
                            const SizedBox(width: 4),
                            Text(
                              info.text,
                              style: TextStyle(fontSize: 11, color: info.color, fontWeight: FontWeight.w500),
                            ),
                          ]),
                        ]),
                      ),
                      // Кнопка выполнения
                      if (!isDone && !isRunning && !isFixing)
                        FilledButton.tonalIcon(
                          onPressed: () => _executeInstallerStep(step),
                          icon: const Icon(Icons.play_arrow, size: 16),
                          label: Text(l10n.agentInstallExecuteStep),
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 32)),
                        ),
                      // Кнопки retry/skip для failed
                      if (status == InstallerStepStatus.failed)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          FilledButton.tonalIcon(
                            onPressed: () => _executeInstallerStep(step),
                            icon: const Icon(Icons.refresh, size: 16),
                            label: Text(l10n.agentInstallRetry),
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 32)),
                          ),
                          const SizedBox(width: 4),
                          TextButton.icon(
                            onPressed: () => setState(() {
                              _installerStepStatuses[step.step] = InstallerStepStatus.skipped;
                            }),
                            icon: const Icon(Icons.skip_next, size: 16),
                            label: Text(l10n.agentInstallSkip),
                            style: TextButton.styleFrom(minimumSize: const Size(0, 32)),
                          ),
                        ]),
                    ]),
                    // Список команд
                    if (step.commands.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, runSpacing: 4, children: step.commands.map((cmd) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: theme.dividerColor),
                          ),
                          child: SelectableText(
                            cmd,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        );
                      }).toList()),
                    ],
                    // Вывод команд (сворачиваемый)
                    if (outputLog.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _buildCommandOutput(outputLog, theme, l10n, step.step),
                    ],
                    // LLM fix log
                    if (llmFixInfo != null && llmFixInfo.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      _buildStepLog(llmFixInfo, theme, l10n),
                    ],
                    // Ошибка (только для failed)
                    if (status == InstallerStepStatus.failed && _installerError != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: SelectableText(
                          _installerError!,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}
