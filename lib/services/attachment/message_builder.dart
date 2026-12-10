/// Абстрактный построитель пользовательских сообщений для LLM-провайдеров.
///
/// Каждый провайдер форматирует сообщения по-разному (текст, массив блоков,
/// с attachments и т.д.). Этот интерфейс абстрагирует различия.
abstract class MessageBuilder {
  /// Сформировать сообщение пользователя с опциональным attachment.
  ///
  /// [question] — текст вопроса пользователя.
  /// [attachmentId] — идентификатор загруженного файла (если есть).
  /// [mimeType] — MIME-тип attachment.
  ///
  /// Возвращает карту в формате, ожидаемом провайдером.
  Map<String, dynamic> buildUserMessage(
    String question, {
    String? attachmentId,
    String? mimeType,
  });
}
