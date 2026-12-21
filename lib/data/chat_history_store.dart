import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Роль сообщения в чате.
enum ChatMessageRole {
  /// Сообщение пользователя.
  user,

  /// Ответ ассистента / агента.
  assistant,

  /// Системное сообщение.
  system,
}

/// Тип промежуточного шага агента (для UI-рендеринга).
enum ChatMessageType {
  /// Обычное текстовое сообщение.
  text,

  /// Вызов инструмента (свёрнутый блок).
  toolCall,

  /// Результат выполнения инструмента (свёрнутый блок).
  toolResult,

  /// HITL-запрос (отменённое действие).
  hitlCancelled,

  /// Финальный ответ агента.
  finalAnswer,

  /// Ошибка.
  error,
}

/// Сообщение чата — единая модель для главного экрана и чата с агентом.
class ChatMessage {
  /// Уникальный идентификатор сообщения.
  final String id;

  /// Роль: пользователь / ассистент / система.
  final ChatMessageRole role;

  /// Текст сообщения.
  final String content;

  /// Временная метка.
  final DateTime timestamp;

  /// Тип сообщения (для UI-рендеринга).
  final ChatMessageType type;

  /// Дополнительные данные: tool name, args, stdout, stderr, exitCode.
  final Map<String, dynamic> metadata;

  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.type = ChatMessageType.text,
    this.metadata = const {},
  });

  /// Сериализация в JSON.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'role': role.name,
      'content': content,
      'timestamp': timestamp.toIso8601String(),
      'type': type.name,
      'metadata': metadata,
    };
  }

  /// Десериализация из JSON.
  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String? ?? '',
      role: ChatMessageRole.values.firstWhere(
        (r) => r.name == json['role'],
        orElse: () => ChatMessageRole.assistant,
      ),
      content: json['content'] as String? ?? '',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '')
          ?? DateTime.now(),
      type: ChatMessageType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => ChatMessageType.text,
      ),
      metadata: (json['metadata'] as Map<String, dynamic>?) ?? {},
    );
  }

  ChatMessage copyWith({
    String? id,
    ChatMessageRole? role,
    String? content,
    DateTime? timestamp,
    ChatMessageType? type,
    Map<String, dynamic>? metadata,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      timestamp: timestamp ?? this.timestamp,
      type: type ?? this.type,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  String toString() =>
      'ChatMessage(id=$id, role=$role, type=$type, content=${content.substring(0, content.length > 50 ? 50 : content.length)}...)';
}

/// Хранилище истории чата — привязано к chatId (server profile id).
///
/// Использует `shared_preferences` для сохранения JSON-массива сообщений.
class ChatHistoryStore {
  static const _prefKeyPrefix = 'chat_history_';
  static const _maxMessages = 200;

  Future<SharedPreferences> _prefs() async {
    return SharedPreferences.getInstance();
  }

  /// Полный ключ для данного chatId.
  String _key(String chatId) => '$_prefKeyPrefix$chatId';

  /// Сохранить список сообщений для данного chatId.
  ///
  /// Если сообщений больше [_maxMessages], старые удаляются.
  Future<void> save(String chatId, List<ChatMessage> messages) async {
    final trimmed = ChatHistoryStore.trimToLimit(messages);
    final jsonList = trimmed.map((m) => m.toJson()).toList();
    final encoded = jsonEncode(jsonList);

    final prefs = await _prefs();
    await prefs.setString(_key(chatId), encoded);
  }

  /// Загрузить сообщения для данного chatId.
  ///
  /// Возвращает пустой список, если история не найдена.
  Future<List<ChatMessage>> load(String chatId) async {
    final prefs = await _prefs();
    final raw = prefs.getString(_key(chatId));
    if (raw == null || raw.isEmpty) return [];

    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// Очистить историю для данного chatId.
  Future<void> clear(String chatId) async {
    final prefs = await _prefs();
    await prefs.remove(_key(chatId));
  }

  /// Проверить, есть ли история для данного chatId.
  Future<bool> hasHistory(String chatId) async {
    final prefs = await _prefs();
    return prefs.containsKey(_key(chatId));
  }

  /// Обрезать список до [_maxMessages] последних элементов.
  static List<ChatMessage> trimToLimit(List<ChatMessage> messages) {
    if (messages.length <= _maxMessages) return messages;
    return messages.sublist(messages.length - _maxMessages);
  }
}
