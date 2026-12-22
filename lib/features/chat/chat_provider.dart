import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_provider.dart';
import '../../data/active_domain_store.dart';
import '../../data/domain_store.dart';
import '../../data/llm_profile_store.dart';
import '../../data/chat_history_store.dart' as store;
import '../../features/settings/settings_provider.dart';
import '../../models/domain.dart';
import '../../models/llm_profile.dart';
import '../../prompts/agent_prompts.dart';
import '../../services/attachment/attachment_factory.dart';
import 'backend_service.dart';
import 'chat_service.dart';
import 'rag_status_provider.dart';

enum MessageRole { user, assistant }

class ChatMessage {
  final String text;
  final MessageRole role;
  final DateTime timestamp;
  final bool isError;
  final String? attachmentId;

  ChatMessage({
    required this.text,
    required this.role,
    required this.timestamp,
    this.isError = false,
    this.attachmentId,
  });

  ChatMessage copyWith({
    String? text,
    MessageRole? role,
    DateTime? timestamp,
    bool? isError,
    String? attachmentId,
  }) {
    return ChatMessage(
      text: text ?? this.text,
      role: role ?? this.role,
      timestamp: timestamp ?? this.timestamp,
      isError: isError ?? this.isError,
      attachmentId: attachmentId ?? this.attachmentId,
    );
  }
}

class ChatState {
  final List<ChatMessage> messages;
  final bool isLoading;
  final String? attachedFileContent;

  const ChatState({
    this.messages = const [],
    this.isLoading = false,
    this.attachedFileContent,
  });

  static const _sentinel = Object();

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? isLoading,
    Object? attachedFileContent = _sentinel,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      attachedFileContent: identical(attachedFileContent, _sentinel)
          ? this.attachedFileContent
          : attachedFileContent as String?,
    );
  }
}

final chatProvider = StateNotifierProvider<ChatNotifier, ChatState>((ref) {
  return ChatNotifier(ref);
});

class ChatNotifier extends StateNotifier<ChatState> {
  static const _chatId = 'main';
  final Ref _ref;

  ChatNotifier(this._ref) : super(const ChatState()) {
    debugPrint('[ChatNotifier] Constructor — loading history for chatId=$_chatId');
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final history = await store.ChatHistoryStore().load(_chatId);
      debugPrint('[ChatNotifier] LOAD chatId=$_chatId, count=${history.length}');
      if (history.isNotEmpty) {
        state = state.copyWith(messages: _convertBack(history));
      }
    } catch (e) {
      debugPrint('[ChatNotifier] LOAD FAILED: $e');
    }
  }

  List<ChatMessage> _convertBack(List<store.ChatMessage> src) {
    return src.map((m) {
      final attachmentId = m.metadata['attachmentId'] as String?;
      return ChatMessage(
        text: m.content,
        role: m.role == store.ChatMessageRole.user ? MessageRole.user : MessageRole.assistant,
        timestamp: m.timestamp,
        isError: m.type == store.ChatMessageType.error,
        attachmentId: attachmentId,
      );
    }).toList();
  }

  ChatService get _chatService {
    final dio = _ref.read(dioProvider);
    return ChatService(dio);
  }

  /// Получить attachmentId из последнего user-сообщения с файлом
  String? _findLastAttachmentId() {
    for (var i = state.messages.length - 1; i >= 0; i--) {
      final msg = state.messages[i];
      if (msg.role == MessageRole.user && msg.attachmentId != null && msg.attachmentId!.isNotEmpty) {
        return msg.attachmentId;
      }
    }
    return null;
  }

  Future<void> sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty && state.attachedFileContent == null) return;

    // Читаем activeDomainId → domain → profile → apiKey
    final activeStore = _ref.read(activeDomainStoreProvider);
    final domainStore = _ref.read(domainStoreProvider);
    final llmStore = _ref.read(llmProfileStoreProvider);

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
      _addErrorMessage('setupRequiredNoKey');
      return;
    }

    // Получаем preset по providerId для baseUrl
    final preset = builtInPresets.firstWhere(
      (p) => p.id == profile!.providerId,
      orElse: () => builtInPresets.first,
    );
    final effectiveBaseUrl = preset.baseUrl;

    // Определяем URL бэкенда: из домена или глобальный
    final backendUrl = domain.backendUrl ?? SettingsNotifier.effectiveBackendUrl;

    final hasFile = state.attachedFileContent != null;
    final fileContent = state.attachedFileContent;

    final displayText = hasFile
        ? '${fileContent!.split('\n').first}\n\n$trimmed'.trim()
        : trimmed;

    final userMessage = ChatMessage(
      text: displayText,
      role: MessageRole.user,
      timestamp: DateTime.now(),
    );

    state = state.copyWith(
      messages: [...state.messages, userMessage],
      isLoading: true,
      attachedFileContent: null,
    );

    final backendService = BackendService(backendUrl);

    try {
      String promptForLlm;
      String? newAttachmentId;

      if (!_ref.read(ragStatusProvider).isNoRag) {
        // === Retrieval mode: бэкенд → chunks → LLM ===
        try {
          final result = await backendService.retrieve(
            domain: domain.value,
            question: trimmed,
          );

          if (result.chunks.isEmpty) {
            promptForLlm = trimmed;
            _addInfoMessage('No chunks retrieved from backend. Sending direct to LLM.');
          } else {
            final context = result.chunks
                .map((c) => c['text'] as String? ?? '')
                .where((t) => t.isNotEmpty)
                .join('\n\n---\n\n');

            promptForLlm = ChatPrompts.retrievalPrompt
                .replaceAll('{context}', context)
                .replaceAll('{question}', trimmed);
          }
        } catch (e) {
          final errorText = e.toString().replaceFirst('Exception: ', '');
          _addInfoMessage('Backend unavailable ($errorText). Sending direct to LLM.');
          promptForLlm = trimmed;
        }
      } else {
        promptForLlm = trimmed;
      }

      if (hasFile) {
        try {
          final factory = AttachmentFactory(
            dio: _ref.read(dioProvider),
            llmProfile: profile,
            apiKey: apiKey,
          );
          final uploader = factory.createUploader();
          newAttachmentId = await uploader.upload(
            fileContent!.codeUnits,
            fileContent.split('\n').first.replaceAll('[Attached file: ', '').replaceAll(']', ''),
            'text/plain',
          );
        } catch (e) {
          final errorText = e.toString().replaceFirst('Exception: ', '');
          _addInfoMessage('File upload failed: $errorText');
          newAttachmentId = null;
        }
      } else {
        newAttachmentId = _findLastAttachmentId();
      }

      final List<Map<String, dynamic>> history = state.messages
          .where((m) => !m.isError)
          .map((m) => <String, dynamic>{
                'role': m.role == MessageRole.user ? 'user' : 'assistant',
                'content': m.text,
              })
          .toList();

      if (history.isNotEmpty && newAttachmentId != null) {
        final factory = AttachmentFactory(
          dio: _ref.read(dioProvider),
          llmProfile: profile,
          apiKey: apiKey,
        );
        final builder = factory.createMessageBuilder();
        final builtMessage = builder.buildUserMessage(promptForLlm, attachmentId: newAttachmentId);
        history[history.length - 1] = builtMessage;
      } else if (history.isNotEmpty) {
        history[history.length - 1] = {
          'role': 'user',
          'content': promptForLlm,
        };
      }

      final response = await _chatService.sendMessage(
        messages: history,
        apiKey: apiKey,
        model: profile.model.trim().isEmpty ? preset.defaultModel : profile.model,
        baseUrl: effectiveBaseUrl,
        providerId: profile.providerId,
      );

      final assistantMessage = ChatMessage(
        text: response.answer,
        role: MessageRole.assistant,
        timestamp: DateTime.now(),
      );

      if (newAttachmentId != null && state.messages.isNotEmpty) {
        final lastIdx = state.messages.length - 1;
        final lastMsg = state.messages[lastIdx];
        if (lastMsg.role == MessageRole.user) {
          state = state.copyWith(
            messages: [
              ...state.messages.take(lastIdx),
              lastMsg.copyWith(attachmentId: newAttachmentId),
              ...state.messages.skip(lastIdx + 1),
            ],
          );
        }
      }

      state = state.copyWith(
        messages: [...state.messages, assistantMessage],
        isLoading: false,
      );
      await _saveHistory();
    } catch (e) {
      final errorText = e.toString().replaceFirst('Exception: ', '');
      _addErrorMessage(errorText);
      await _saveHistory();
    }
  }

  void _addInfoMessage(String text) {
    final infoMessage = ChatMessage(
      text: text,
      role: MessageRole.assistant,
      timestamp: DateTime.now(),
      isError: false,
    );

    state = state.copyWith(
      messages: [...state.messages, infoMessage],
      isLoading: false,
    );
  }

  void _addErrorMessage(String text) {
    final errorMessage = ChatMessage(
      text: text,
      role: MessageRole.assistant,
      timestamp: DateTime.now(),
      isError: true,
    );

    state = state.copyWith(
      messages: [...state.messages, errorMessage],
      isLoading: false,
    );
  }

  Future<void> _saveHistory() async {
    try {
      await store.ChatHistoryStore().save(_chatId, _convertMessages(state.messages));
      debugPrint('[ChatNotifier] SAVE chatId=$_chatId, count=${state.messages.length}');
    } catch (e) {
      debugPrint('[ChatNotifier] SAVE FAILED: $e');
    }
  }

  List<store.ChatMessage> _convertMessages(List<ChatMessage> src) {
    return src.map((m) {
      final metadata = <String, dynamic>{};
      if (m.attachmentId != null && m.attachmentId!.isNotEmpty) {
        metadata['attachmentId'] = m.attachmentId;
      }
      return store.ChatMessage(
        id: '',
        role: m.role == MessageRole.user ? store.ChatMessageRole.user : store.ChatMessageRole.assistant,
        content: m.text,
        timestamp: m.timestamp,
        type: m.isError ? store.ChatMessageType.error : store.ChatMessageType.text,
        metadata: metadata,
      );
    }).toList();
  }

  void clearChat() {
    state = const ChatState();
    store.ChatHistoryStore().clear(_chatId);
  }

  /// Убрать устаревшие сообщения об ошибках настройки (`setupRequired*`),
  /// когда домен/LLM-профиль уже настроены.
  void clearSetupErrors() {
    final filtered = state.messages
        .where((m) => !(m.isError && m.text.startsWith('setupRequired')))
        .toList();
    if (filtered.length == state.messages.length) return;
    state = state.copyWith(messages: filtered);
    _saveHistory();
  }

  void setAttachedFile(String fileName, String content) {
    state = state.copyWith(
      attachedFileContent: '[Attached file: $fileName]\n\n$content',
    );
  }

  void clearAttachedFile() {
    state = state.copyWith(attachedFileContent: null);
  }
}
