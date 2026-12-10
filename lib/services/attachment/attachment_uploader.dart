/// Абстрактный загрузчик файлов для LLM-провайдеров.
///
/// Каждый провайдер (GigaChat, DeepSeek и т.д.) реализует этот интерфейс
/// для загрузки файла и получения идентификатора, который затем используется
/// в сообщениях.
abstract class AttachmentUploader {
  /// Загрузить файл и вернуть его идентификатор для провайдера.
  ///
  /// [bytes] — содержимое файла.
  /// [fileName] — имя файла.
  /// [mimeType] — MIME-тип файла.
  Future<String> upload(List<int> bytes, String fileName, String mimeType);
}
