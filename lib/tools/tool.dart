/// Класс инструмента для выполнения команд на сервере через SSH.
///
/// Tools выполняются на сервере пользователя через SSH-соединение из Flutter.
/// Не на бэкенде.
class Tool {
  /// Уникальный идентификатор инструмента
  final String name;

  /// Описание инструмента для LLM (function-calling)
  final String description;

  /// Параметры инструмента (JSON schema для function-calling)
  final Map<String, dynamic> parameters;

  /// Флаг: опасная команда (требует HITL подтверждения)
  final bool isDangerous;

  /// Название инструмента для отображения в UI
  String get displayName {
    switch (name) {
      case 'read_file':
        return 'Прочитать файл';
      case 'write_file':
        return 'Записать файл';
      case 'systemctl_status':
        return 'Статус сервиса';
      case 'systemctl_restart':
        return 'Перезапустить сервис';
      case 'get_logs':
        return 'Логи сервиса';
      case 'check_ports':
        return 'Проверить порты';
      case 'validate_config':
        return 'Проверить конфиг';
      case 'retrieve_knowledge':
        return 'База знаний (RAG)';
      default:
        return name;
    }
  }

  const Tool({
    required this.name,
    required this.description,
    required this.parameters,
    required this.isDangerous,
  });
}

  /// Список всех доступных инструментов
  class ToolRegistry {
  static const List<Tool> all = [
    read_file_tool,
    write_file_tool,
    systemctl_status_tool,
    systemctl_restart_tool,
    get_logs_tool,
    check_ports_tool,
    validate_config_tool,
    retrieve_knowledge_tool,
    log_action_tool,
    read_actions_log_tool,
  ];

  /// Инструмент: прочитать файл
  static const Tool read_file_tool = Tool(
    name: 'read_file',
    description:
        'Прочитать содержимое файла. Безопасная команда — выполняется без подтверждения.',
    parameters: {
      'type': 'object',
      'properties': {
        'path': {
          'type': 'string',
          'description': 'Путь к файлу на сервере',
        },
      },
      'required': ['path'],
    },
    isDangerous: false,
  );

  /// Инструмент: записать файл
  static const Tool write_file_tool = Tool(
    name: 'write_file',
    description:
        'Записать содержимое в файл. Опасная команда — требует подтверждения пользователя.',
    parameters: {
      'type': 'object',
      'properties': {
        'path': {
          'type': 'string',
          'description': 'Путь к файлу на сервере',
        },
        'content': {
          'type': 'string',
          'description': 'Содержимое для записи',
        },
      },
      'required': ['path', 'content'],
    },
    isDangerous: true,
  );

  /// Инструмент: статус сервиса
  static const Tool systemctl_status_tool = Tool(
    name: 'systemctl_status',
    description:
        'Проверить статус systemd-сервиса. Безопасная команда.',
    parameters: {
      'type': 'object',
      'properties': {
        'service': {
          'type': 'string',
          'description': 'Имя сервиса',
        },
      },
      'required': ['service'],
    },
    isDangerous: false,
  );

  /// Инструмент: перезапуск сервиса
  static const Tool systemctl_restart_tool = Tool(
    name: 'systemctl_restart',
    description:
        'Перезапустить systemd-сервис. Опасная команда — требует подтверждения.',
    parameters: {
      'type': 'object',
      'properties': {
        'service': {
          'type': 'string',
          'description': 'Имя сервиса',
        },
      },
      'required': ['service'],
    },
    isDangerous: true,
  );

  /// Инструмент: получить логи
  static const Tool get_logs_tool = Tool(
    name: 'get_logs',
    description: 'Получить последние 50 строк логов сервиса.',
    parameters: {
      'type': 'object',
      'properties': {
        'service': {
          'type': 'string',
          'description': 'Имя сервиса',
        },
      },
      'required': ['service'],
    },
    isDangerous: false,
  );

  /// Инструмент: проверить порты
  static const Tool check_ports_tool = Tool(
    name: 'check_ports',
    description: 'Проверить слушающие TCP-порты.',
    parameters: {
      'type': 'object',
      'properties': {},
    },
    isDangerous: false,
  );

  /// Инструмент: проверить конфиг
  static const Tool validate_config_tool = Tool(
    name: 'validate_config',
    description:
        'Проверить конфигурацию Flexisip (flexisip -t).',
    parameters: {
      'type': 'object',
      'properties': {},
    },
    isDangerous: false,
  );

  /// Инструмент: retrieve_knowledge (RAG)
  static const Tool retrieve_knowledge_tool = Tool(
    name: 'retrieve_knowledge',
    description:
        'Поиск информации в базе знаний SolPlatform по домену. Используйте для вопросов о конфигурации, архитектуре, настройке сервисов (flexisip, asterisk, nginx и др.).',
    parameters: {
      'type': 'object',
      'properties': {
        'domain': {
          'type': 'string',
          'description': 'Домен/тема: flexisip, asterisk, nginx, firewall, ssl, linux',
        },
        'question': {
          'type': 'string',
          'description': 'Вопрос для поиска в базе знаний',
        },
      },
      'required': ['domain', 'question'],
    },
    isDangerous: false,
  );

  /// Инструмент: log_action — запись действия в журнал на сервере
  static const Tool log_action_tool = Tool(
    name: 'log_action',
    description:
        'Записать действие в журнал действий сервера (~/.solagent/actions.log). '
        'Используйте для записи важных действий: установка пакетов, изменение конфигураций, '
        'перезапуск сервисов. Формат: JSON-line с timestamp, action, command, summary, session_id.',
    parameters: {
      'type': 'object',
      'properties': {
        'action': {
          'type': 'string',
          'description': 'Тип действия: install, config_change, service_restart, etc.',
        },
        'command': {
          'type': 'string',
          'description': 'Выполненная команда',
        },
        'summary': {
          'type': 'string',
          'description': 'Краткое описание что было сделано',
        },
      },
      'required': ['action', 'command', 'summary'],
    },
    isDangerous: false,
  );

  /// Инструмент: read_actions_log — чтение журнала действий сервера
  static const Tool read_actions_log_tool = Tool(
    name: 'read_actions_log',
    description:
        'Прочитать записи из журнала действий сервера (~/.solagent/actions.log). '
        'Поддерживает поиск по тексту (query), пропуск первых строк (offset) и лимит (limit). '
        'Используйте в начале сессии для понимания контекста, или для поиска конкретных действий.',
    parameters: {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'description': 'Текст для поиска (case-insensitive grep). Если задан — фильтрует записи.',
        },
        'offset': {
          'type': 'integer',
          'description': 'Пропустить первые N строк из результата (по умолчанию 0).',
        },
        'limit': {
          'type': 'integer',
          'description': 'Вернуть не более N строк (по умолчанию 50).',
        },
      },
      'required': [],
    },
    isDangerous: false,
  );

  /// Получить инструмент по имени
  static Tool? byName(String name) {
    return all.firstWhere(
      (t) => t.name == name,
      orElse: () => throw ArgumentError('Unknown tool: $name'),
    );
  }
}
