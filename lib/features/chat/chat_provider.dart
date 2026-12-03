import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_provider.dart';
import '../../features/settings/settings_provider.dart';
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
  ChatNotifier(this._ref) : super(const ChatState());

  final Ref _ref;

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

      // Объединяем с файлом, если есть
      final fullTextForLlm = hasFile
          ? '$fileContent\n\n---\n\n$promptForLlm'.trim()
          : promptForLlm;

      // Формируем историю для LLM
      final history = state.messages
          .where((m) => !m.isError)
          .map((m) => {
                'role': m.role == MessageRole.user ? 'user' : 'assistant',
                'content': m.text,
              })
          .toList();

      // Заменяем последнее сообщение на версию с полным текстом
      if (history.isNotEmpty) {
        history[history.length - 1] = {
          'role': 'user',
          'content': fullTextForLlm,
        };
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
    } catch (e) {
      final errorText = e.toString().replaceFirst('Exception: ', '');
      _addErrorMessage(errorText);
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

  void clearChat() {
    state = const ChatState();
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
