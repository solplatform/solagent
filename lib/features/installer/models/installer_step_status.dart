/// Статус выполнения шага установки.
enum InstallerStepStatus {
  /// Ожидает выполнения
  pending,

  /// Выполняется
  running,

  /// Успешно завершён
  completed,

  /// Ошибка выполнения (требует внимания пользователя)
  failed,

  /// Пропущен (checkCommand вернул 0 или пользователь пропустил)
  skipped,

  /// LLM анализирует ошибку и готовит исправление
  fixing,

  /// LLM исправила команду и выполнила успешно
  retried,
}

extension InstallerStepStatusX on InstallerStepStatus {
  /// Шаг завершён (успешно или пропущен) — команды больше не выполняются.
  bool get isDone =>
      this == InstallerStepStatus.completed ||
      this == InstallerStepStatus.skipped ||
      this == InstallerStepStatus.retried;

  /// Шаг находится в активной фазе выполнения.
  bool get isBusy =>
      this == InstallerStepStatus.running || this == InstallerStepStatus.fixing;
}

/// Разбор статуса из persisted-строки (неизвестное → pending).
InstallerStepStatus parseInstallerStepStatus(String? name) {
  for (final value in InstallerStepStatus.values) {
    if (value.name == name) return value;
  }
  return InstallerStepStatus.pending;
}
