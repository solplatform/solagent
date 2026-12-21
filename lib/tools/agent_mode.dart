/// Режим работы агента.
///
/// - [consultant] — обычный чат: отвечает на вопросы, может проверять сервер;
/// - [research] — исследование среды: read-only аудит сервера;
/// - [diagnostics] — диагностика: поиск причины проблемы по симптому.
enum AgentMode {
  consultant,
  research,
  diagnostics,
}

extension AgentModeInfo on AgentMode {
  /// Строковый идентификатор режима (логи, метаданные сообщений).
  String get id {
    switch (this) {
      case AgentMode.consultant:
        return 'consultant';
      case AgentMode.research:
        return 'research';
      case AgentMode.diagnostics:
        return 'diagnostics';
    }
  }

  /// Максимальное число итераций агентного цикла по умолчанию для режима.
  int get defaultMaxIterations {
    switch (this) {
      case AgentMode.consultant:
        return 12;
      case AgentMode.research:
        return 35;
      case AgentMode.diagnostics:
        return 35;
    }
  }
}
