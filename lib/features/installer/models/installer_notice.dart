/// Тип информационного сообщения установщика (для панели сообщений).
enum InstallerNoticeKind {
  info,
  success,
  warning,
  error,
  fix,
}

/// Сообщение о ходе установки (about, завершение шага, LLM-fix, ошибка).
class InstallerNotice {
  final InstallerNoticeKind kind;
  final String message;
  final DateTime createdAt;

  InstallerNotice({
    required this.kind,
    required this.message,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();
}
