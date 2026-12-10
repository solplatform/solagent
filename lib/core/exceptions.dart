/// Исключение, выбрасываемое когда attachment (прикреплённый файл)
/// больше недоступен на стороне LLM-провайдера (404 / истёк TTL).
class AttachmentExpiredException implements Exception {
  /// Название провайдера, у которого файл стал недоступен.
  final String providerName;

  /// Идентификатор файла, который больше не найден.
  final String attachmentId;

  const AttachmentExpiredException({
    required this.providerName,
    required this.attachmentId,
  });

  @override
  String toString() =>
      'Attachment expired (provider: $providerName, id: $attachmentId)';
}
