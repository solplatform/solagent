import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_provider.dart';
import '../../data/chat_history_store.dart' as store;
import '../../features/settings/settings_provider.dart';
import '../../services/attachment/attachment_factory.dart';
import 'backend_service.dart';
import 'chat_service.dart';

enum MessageRole { user, assistant }

class ChatMessage {
  final String text;
  final MessageRole role;
  final DateTime timestamp;
  final bool isError;

  ChatMessage({
    required this.text,
    required this.role,
    required this.timestamp,
    this.isError = false,
  });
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
    return src.map((m) => ChatMessage(
      text: m.content,
      role: m.role == store.ChatMessageRole.user ? MessageRole.user : MessageRole.assistant,
      timestamp: m.timestamp,
      isError: m.type == store.ChatMessageType.error,
    )).toList();
  }

  ChatService get _chatService {
    final dio = _ref.read(dioProvider);
    return ChatService(dio);
  }

  BackendService get _backendService {
    return BackendService();
  }

  Future<void> sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty && state.attachedFileContent == null) return;

    final settings = _ref.read(settingsProvider);

    if (settings.apiKey.trim().isEmpty) {
      _addErrorMessage('Please set an API key in Settings first.');
      return;
    }

    if (settings.baseUrl.trim().isEmpty) {
      _addErrorMessage('Base URL is not set.');
      return;
    }

    final hasFile = state.attachedFileContent != null;
    final fileContent = state.attachedFileContent;

    // Текст, который увидит пользователь в истории (короткий)
    final displayText = hasFile
        ? '${fileContent!.split('\n').first}\n\n$trimmed'.trim()
        : trimmed;

    // Сообщение пользователя в историю (короткое)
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

    try {
      String promptForLlm;
      String? attachmentId;

      if (settings.useRetrieval) {
        // === Retrieval mode: бэкенд → chunks → LLM ===
        try {
          final result = await _backendService.retrieve(
            domain: settings.domain,
            question: trimmed,
          );

          if (result.chunks.isEmpty) {
            // Нет chunks — fallback на прямой LLM
            promptForLlm = trimmed;
            _addInfoMessage('No chunks retrieved from backend. Sending direct to LLM.');
          } else {
            // Формируем контекст из chunks
            final context = result.chunks
                .map((c) => c['text'] as String? ?? '')
                .where((t) => t.isNotEmpty)
                .join('\n\n---\n\n');

            promptForLlm = 'Контекст из базы знаний:\n\n$context\n\nВопрос: $trimmed';
          }
        } catch (e) {
          // Бэкенд недоступен — fallback на прямой LLM
          final errorText = e.toString().replaceFirst('Exception: ', '');
          _addInfoMessage('Backend unavailable ($errorText). Sending direct to LLM.');
          promptForLlm = trimmed;
        }
      } else {
        // === Direct mode: как раньше, напрямую в LLM ===
        promptForLlm = trimmed;
      }

      // Загружаем файл через AttachmentUploader и формируем сообщение через MessageBuilder
      if (hasFile) {
        try {
          final factory = AttachmentFactory(
            dio: _ref.read(dioProvider),
            settings: settings,
          );
          final uploader = factory.createUploader();
          attachmentId = await uploader.upload(
            fileContent!.codeUnits,
            fileContent.split('\n').first.replaceAll('[Attached file: ', '').replaceAll(']', ''),
            'text/plain',
          );
        } catch (e) {
          final errorText = e.toString().replaceFirst('Exception: ', '');
          _addInfoMessage('File upload failed: $errorText');
          attachmentId = null;
        }
      }

      // Формируем историю для LLM
      final List<Map<String, dynamic>> history = state.messages
          .where((m) => !m.isError)
          .map((m) => <String, dynamic>{
                'role': m.role == MessageRole.user ? 'user' : 'assistant',
                'content': m.text,
              })
          .toList();

      // Заменяем последнее сообщение на версию с attachment (если есть файл)
      if (history.isNotEmpty) {
        final factory = AttachmentFactory(
          dio: _ref.read(dioProvider),
          settings: settings,
        );
        final builder = factory.createMessageBuilder();
        final builtMessage = builder.buildUserMessage(promptForLlm, attachmentId: attachmentId);
        history[history.length - 1] = builtMessage;
      }

      final response = await _chatService.sendMessage(
        messages: history,
        apiKey: settings.apiKey,
        model: settings.model.isEmpty ? 'gpt-4o' : settings.model,
        baseUrl: settings.baseUrl,
        provider: settings.provider,
      );

      final assistantMessage = ChatMessage(
        text: response.answer,
        role: MessageRole.assistant,
        timestamp: DateTime.now(),
      );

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
    return src.map((m) => store.ChatMessage(
      id: '',
      role: m.role == MessageRole.user ? store.ChatMessageRole.user : store.ChatMessageRole.assistant,
      content: m.text,
      timestamp: m.timestamp,
      type: m.isError ? store.ChatMessageType.error : store.ChatMessageType.text,
    )).toList();
  }

  void clearChat() {
    state = const ChatState();
    store.ChatHistoryStore().clear(_chatId);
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
