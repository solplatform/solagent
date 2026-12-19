import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_selector/file_selector.dart';
import 'package:go_router/go_router.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'dart:io' show Platform;

import 'package:sol_agent/l10n/app_localizations.dart';
import '../../data/chat_history_store.dart' as chat_store;
import '../../data/active_domain_store.dart';
import '../../data/domain_store.dart';
import '../../models/domain.dart';
import '../../features/chat/rag_status_provider.dart';
import 'chat_provider.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  late AppLocalizations _l10n;
  String? _lastDirectory;
  Future<Domain?>? _activeDomainFuture;

  // Навигация по истории сообщений
  int _historyIndex = -1;
  List<String> get _userMessages =>
      ref.read(chatProvider).messages.where((m) => m.role == MessageRole.user).map((m) => m.text).toList();

  @override
  void initState() {
    super.initState();
    _activeDomainFuture = _getActiveDomain();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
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
    // Пересчитываем user-сообщения каждый раз (вдруг добавили новое)
    final messages = _userMessages;
    if (messages.isEmpty) return;

    if (direction > 0) {
      // Вниз — к последнему сообщению
      if (_historyIndex < messages.length - 1) {
        _historyIndex++;
        _controller.text = messages[_historyIndex];
        _controller.selection = TextSelection.fromPosition(
          TextPosition(offset: _controller.text.length),
        );
      }
    } else {
      // Вверх — к первому сообщению
      if (_historyIndex > 0) {
        _historyIndex--;
        _controller.text = messages[_historyIndex];
        _controller.selection = TextSelection.fromPosition(
          TextPosition(offset: _controller.text.length),
        );
      } else if (_historyIndex == 0) {
        // Достигли начала — очищаем поле
        _historyIndex = -1;
        _controller.clear();
      }
    }
    setState(() {});
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isEmpty && ref.read(chatProvider).attachedFileContent == null) return;

    ref.read(chatProvider.notifier).sendMessage(text);
    _controller.clear();
    _scrollToBottom();
  }

  /// Очистить экран (без подтверждения)
  void _clearScreen() {
    ref.read(chatProvider.notifier).clearChat();
  }

  /// Очистить историю (с подтверждением)
  Future<void> _clearHistory() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.clearHistoryConfirmTitle),
            content: Text(l10n.clearHistoryConfirmMessage('SolAgent')),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.clearCancel)),
              FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.clearConfirm)),
            ],
          ),
        ) ?? false;
    if (!confirmed) return;
    ref.read(chatProvider.notifier).clearChat();
    await chat_store.ChatHistoryStore().clear('main');
  }

  Future<void> _pickFile() async {
    final typeGroup = <XTypeGroup>[
      const XTypeGroup(
        label: 'Documents',
        extensions: ['txt', 'md', 'pdf'],
      ),
    ];

    final file = await openFile(
      acceptedTypeGroups: typeGroup,
      initialDirectory: _lastDirectory,
    );
    if (file == null) return;

    // Запоминаем директорию для следующего открытия
    final dir = file.path.substring(0, file.path.lastIndexOf('/'));
    if (dir.isNotEmpty) _lastDirectory = dir;

    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final ext = file.name.split('.').last.toLowerCase();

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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$_l10n.file_read_error: empty file'),
            duration: const Duration(seconds: 2),
          ),
        );
        return;
      }

      ref.read(chatProvider.notifier).setAttachedFile(file.name, content);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$_l10n.file_read_error: ${e.toString()}'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  /// Показать bottom sheet с выбором домена
  Future<void> _showDomainSelector() async {
    final activeStore = ref.read(activeDomainStoreProvider);
    final domainStore = ref.read(domainStoreProvider);
    final currentId = await activeStore.getActiveDomainId();
    final domains = await domainStore.loadAll();

    if (!mounted) return;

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
                  _l10n.selectDomainTitle,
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
                    _l10n.noDomainsConfigured,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ...domains.map((d) {
                final isActive = d.id == currentId;
                final displayName = d.isNoRag ? _l10n.noRagDomainName : d.name;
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
        ref.read(chatProvider.notifier).clearSetupErrors();
        setState(() {
          _activeDomainFuture = _getActiveDomain();
        });
      }
    });
  }

  /// Получить активный домен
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

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider);
    final attachedContent = ref.watch(
      chatProvider.select((state) => state.attachedFileContent),
    );
    final ragState = ref.watch(ragStatusProvider);
    _l10n = AppLocalizations.of(context);

    ref.listen<String?>(activeDomainStateProvider, (previous, next) {
      if (previous != next) {
        setState(() {
          _activeDomainFuture = _getActiveDomain();
        });
        ref.read(chatProvider.notifier).clearSetupErrors();
      }
    });
    ref.listen<int>(settingsRevisionProvider, (previous, next) {
      if (previous != next) {
        setState(() {
          _activeDomainFuture = _getActiveDomain();
        });
        ref.read(ragStatusProvider.notifier).load();
        ref.read(chatProvider.notifier).clearSetupErrors();
      }
    });

    ref.listen(chatProvider, (previous, next) {
      if (previous?.messages.length != next.messages.length) {
        _scrollToBottom();
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: FutureBuilder<Domain?>(
          future: _activeDomainFuture,
          builder: (ctx, snapshot) {
            final domain = snapshot.data;
            final hasDomain = domain != null;
            final displayName = hasDomain
                ? (domain.isNoRag ? _l10n.noRagDomainName : domain.name)
                : null;
            Widget domainChip;
            if (hasDomain) {
              domainChip = InkWell(
                onTap: _showDomainSelector,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.public,
                        size: 10,
                        color: Theme.of(ctx).colorScheme.onPrimaryContainer,
                      ),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          displayName!,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                            color: Theme.of(ctx).colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.arrow_drop_down,
                        size: 12,
                        color: Theme.of(ctx).colorScheme.onPrimaryContainer,
                      ),
                    ],
                  ),
                ),
              );
            } else {
              domainChip = InkWell(
                onTap: _showDomainSelector,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.help_outline,
                        size: 12,
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          _l10n.selectDomain,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.arrow_drop_down,
                        size: 16,
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              );
            }
            // Два ряда: SolAgent сверху, домен + RAG снизу
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SolAgent',
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: domainChip,
                    ),
                    if (ragState.isNoRag) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Theme.of(ctx).colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.signal_cellular_off,
                              size: 11,
                              color: Theme.of(ctx).colorScheme.onErrorContainer,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'RAG off',
                              style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                                color: Theme.of(ctx).colorScheme.onErrorContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            );
          },
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.terminal),
            tooltip: _l10n.serversNavTitle,
            onPressed: () => context.push('/servers'),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: _l10n.clearScreenTooltip,
            onSelected: (v) {
              if (v == 'clear_screen') _clearScreen();
              if (v == 'clear_history') _clearHistory();
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'clear_screen', child: Text(_l10n.clearScreen)),
              PopupMenuItem(value: 'clear_history', child: Text(_l10n.clearHistory)),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: _l10n.settings,
            onPressed: () => context.push('/settings'),
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: _l10n.helpTitle,
            onPressed: () => context.push('/help'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: chatState.messages.isEmpty
                ? _buildEmptyState(context, _l10n)
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount: chatState.messages.length,
                    itemBuilder: (context, index) {
                      return _MessageBubble(message: chatState.messages[index]);
                    },
                  ),
          ),
          if (chatState.isLoading) _buildLoadingBar(context, _l10n),
          if (attachedContent != null)
            _buildFilePreview(context, _l10n, attachedContent),
          _buildInputBar(context, _l10n),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.chat_bubble_outline, size: 64, color: theme.colorScheme.outline),
          const SizedBox(height: 16),
          Text(
            l10n.no_messages,
            style: TextStyle(color: theme.colorScheme.outline, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.start_conversation,
            style: TextStyle(
              color: theme.colorScheme.outline.withValues(alpha: 0.6),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingBar(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            l10n.thinking,
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilePreview(
    BuildContext context,
    AppLocalizations l10n,
    String content,
  ) {
    // Парсим имя файла из "[Attached file: filename]"
    final header = content.split('\n').first;
    final fileName = header
        .replaceAll('[Attached file: ', '')
        .replaceAll(']', '');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.3),
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          Row(
            children: [
              Icon(Icons.insert_drive_file, size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  fileName,
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              ref.read(chatProvider.notifier).clearAttachedFile();
            },
            child: Container(
              padding: const EdgeInsets.all(4),
              child: const Icon(Icons.close, size: 16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final hasHistory = _userMessages.isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.attach_file_outlined),
              tooltip: l10n.attach_file,
              onPressed: _pickFile,
            ),
            // Кнопки навигации по истории (десктоп — слева от TextField)
            if (hasHistory && _isDesktop) ...[
              _buildHistoryButton(theme, Icons.arrow_upward, () => _navigateHistory(-1), _historyIndex > 0),
              const SizedBox(width: 2),
              _buildHistoryButton(theme, Icons.arrow_downward, () => _navigateHistory(1), _historyIndex < _userMessages.length - 1),
              const SizedBox(width: 4),
            ],
            Expanded(
              child: TextField(
                controller: _controller,
                decoration: InputDecoration(
                  hintText: l10n.enter_message,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest,
                ),
                maxLines: null,
                minLines: 1,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
            // Кнопки навигации по истории (мобильные — справа от TextField)
            if (hasHistory && _isMobile) ...[
              const SizedBox(width: 4),
              _buildHistoryButton(theme, Icons.arrow_upward, () => _navigateHistory(-1), _historyIndex > 0),
              const SizedBox(width: 2),
              _buildHistoryButton(theme, Icons.arrow_downward, () => _navigateHistory(1), _historyIndex < _userMessages.length - 1),
            ],
            const SizedBox(width: 4),
            Material(
              color: theme.colorScheme.primary,
              shape: const CircleBorder(),
              child: IconButton(
                icon: const Icon(Icons.send_rounded, color: Colors.white),
                onPressed: _sendMessage,
              ),
            ),
          ],
        ),
      ),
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

  bool get _isDesktop => !kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);
  bool get _isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
}

class _MessageBubble extends StatelessWidget {
  final ChatMessage message;

  const _MessageBubble({required this.message});

  static String _resolveErrorKey(String key, AppLocalizations l10n) {
    switch (key) {
      case 'setupRequiredMessage':
        return l10n.setupRequiredMessage;
      case 'setupRequiredDomain':
        return l10n.setupRequiredDomain;
      case 'setupRequiredProfile':
        return l10n.setupRequiredProfile;
      case 'setupRequiredNoKey':
        return l10n.setupRequiredNoKey;
      default:
        return key;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == MessageRole.user;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    final displayText = message.isError
        ? _resolveErrorKey(message.text, l10n)
        : message.text;

    final backgroundColor = message.isError
        ? theme.colorScheme.errorContainer
        : isUser
            ? theme.colorScheme.primary
            : theme.colorScheme.surfaceContainerHighest;

    final textColor = message.isError
        ? theme.colorScheme.onErrorContainer
        : isUser
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Icon(
                Icons.smart_toy_outlined,
                size: 18,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.78,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    displayText,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 15,
                      height: 1.4,
                    ),
                  ),
                  if (!isUser && !message.isError) ...[
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: () async {
                        await Clipboard.setData(ClipboardData(text: message.text));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(l10n.copied_to_clipboard),
                              duration: const Duration(seconds: 1),
                            ),
                          );
                        }
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.copy_rounded,
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            l10n.copy,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 16,
              backgroundColor: theme.colorScheme.secondaryContainer,
              child: Icon(
                Icons.person_outline,
                size: 18,
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
