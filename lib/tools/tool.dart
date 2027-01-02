import '../../prompts/agent_prompts.dart';
import '../l10n/app_localizations.dart';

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
  String displayName([AppLocalizations? l10n]) {
    if (l10n != null) {
      switch (name) {
        case 'run_command':
          return l10n.toolRunCommand;
        case 'read_file':
          return l10n.toolReadFile;
        case 'write_file':
          return l10n.toolWriteFile;
        case 'systemctl_status':
          return l10n.toolSystemctlStatus;
        case 'systemctl_restart':
          return l10n.toolSystemctlRestart;
        case 'get_logs':
          return l10n.toolGetLogs;
        case 'check_ports':
          return l10n.toolCheckPorts;
        case 'validate_config':
          return l10n.toolValidateConfig;
        case 'retrieve_knowledge':
          return l10n.toolRetrieveKnowledge;
        case 'request_user_input':
          return l10n.toolRequestUserInput;
      }
    }
    return name;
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
  static final List<Tool> all = [
    runCommandTool,
    readFileTool,
    writeFileTool,
    systemctlStatusTool,
    systemctlRestartTool,
    getLogsTool,
    checkPortsTool,
    validateConfigTool,
    retrieveKnowledgeTool,
    requestUserInputTool,
    logActionTool,
    readActionsLogTool,
  ];

  /// Инструмент: выполнить shell-команду на сервере.
  ///
  /// Универсальный инструмент для исследования среды и диагностики.
  /// По соглашению read-only пробы выполняются им же; НЕ помечен HITL,
  /// чтобы не блокировать агентный цикл подтверждениями.
  static final Tool runCommandTool = Tool(
    name: 'run_command',
    description: AgentPrompts.toolDescriptions['run_command']!,
    parameters: {
      'type': 'object',
      'properties': {
        'command': {
          'type': 'string',
          'description': 'Shell-команда для выполнения на сервере (неинтерактивная)',
        },
        'timeout_seconds': {
          'type': 'integer',
          'description': 'Максимальное время без вывода, сек (по умолчанию 60)',
        },
      },
      'required': ['command'],
    },
    isDangerous: false,
  );

  /// Инструмент: прочитать файл
  static final Tool readFileTool = Tool(
    name: 'read_file',
    description: AgentPrompts.toolDescriptions['read_file']!,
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
  static final Tool writeFileTool = Tool(
    name: 'write_file',
    description: AgentPrompts.toolDescriptions['write_file']!,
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
  static final Tool systemctlStatusTool = Tool(
    name: 'systemctl_status',
    description: AgentPrompts.toolDescriptions['systemctl_status']!,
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
  static final Tool systemctlRestartTool = Tool(
    name: 'systemctl_restart',
    description: AgentPrompts.toolDescriptions['systemctl_restart']!,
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
  static final Tool getLogsTool = Tool(
    name: 'get_logs',
    description: AgentPrompts.toolDescriptions['get_logs']!,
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
  static final Tool checkPortsTool = Tool(
    name: 'check_ports',
    description: AgentPrompts.toolDescriptions['check_ports']!,
    parameters: {
      'type': 'object',
      'properties': {},
    },
    isDangerous: false,
  );

  /// Инструмент: проверить конфиг
  static final Tool validateConfigTool = Tool(
    name: 'validate_config',
    description: AgentPrompts.toolDescriptions['validate_config']!,
    parameters: {
      'type': 'object',
      'properties': {},
    },
    isDangerous: false,
  );

  /// Инструмент: retrieve_knowledge (RAG)
  static final Tool retrieveKnowledgeTool = Tool(
    name: 'retrieve_knowledge',
    description: AgentPrompts.toolDescriptions['retrieve_knowledge']!,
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

  /// Инструмент: request_user_input — запросить параметр у пользователя
  static final Tool requestUserInputTool = Tool(
    name: 'request_user_input',
    description: AgentPrompts.toolDescriptions['request_user_input']!,
    parameters: {
      'type': 'object',
      'properties': {
        'prompt': {
          'type': 'string',
          'description': 'Question or description of what parameter to ask (e.g. "What is the domain name?")',
        },
        'kind': {
          'type': 'string',
          'enum': ['text', 'single_choice'],
          'description': 'Input kind: "text" for free text, "single_choice" for radio buttons with options + custom answer',
        },
        'options': {
          'type': 'array',
          'items': {'type': 'string'},
          'description': 'List of options for single_choice kind (ignored for text)',
        },
        'field': {
          'type': 'string',
          'description': 'Field name being requested (e.g. "domain", "password", "project_number")',
        },
      },
      'required': ['prompt', 'kind', 'field'],
    },
    isDangerous: false,
  );

  /// Инструмент: log_action — запись действия в журнал на сервере
  static final Tool logActionTool = Tool(
    name: 'log_action',
    description: AgentPrompts.toolDescriptions['log_action']!,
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
  static final Tool readActionsLogTool = Tool(
    name: 'read_actions_log',
    description: AgentPrompts.toolDescriptions['read_actions_log']!,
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

  /// Получить инструмент по имени (null, если инструмент неизвестен).
  static Tool? byName(String name) {
    for (final t in all) {
      if (t.name == name) return t;
    }
    return null;
  }
}