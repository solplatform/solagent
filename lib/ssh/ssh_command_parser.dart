/// Разбор пользовательской SSH-команды подключения.
///
/// Нужен для случая, когда облачная консоль (Yandex Cloud и т.п.) выдаёт
/// готовую команду вида `ssh -l serj 153.51.189.196`: пользователь вставляет
/// её в диалог «Добавить сервер», а SolAgent достаёт из неё логин, хост, порт
/// и путь к ключу (`-i`). Аутентификация дальше идёт штатно: пароль или
/// локальные ключи `~/.ssh/id_*` (desktop), как обычным `ssh`.
library;

/// Тип ошибки разбора SSH-команды (для локализации в UI).
enum SshCommandError {
  /// Пустая строка / нет команды.
  empty,

  /// В тексте нет команды `ssh ...`.
  notSsh,

  /// В команде не найден хост назначения.
  noHost,

  /// Некорректный порт (`-p`, `-o Port=...`, `host:port`).
  invalidPort,

  /// Некорректный синтаксис (например, опция без аргумента).
  invalidCommand,
}

/// Исключение разбора SSH-команды.
class SshCommandParseException implements Exception {
  final SshCommandError error;
  final String? detail;

  const SshCommandParseException(this.error, [this.detail]);

  @override
  String toString() =>
      'SshCommandParseException($error${detail == null ? '' : ': $detail'})';
}

/// Результат разбора SSH-команды.
class SshCommandTarget {
  /// Логин (`-l`, `user@host`, `-o User=...`), если указан.
  final String? username;

  /// Хост назначения (без `user@` и без квадратных скобок IPv6).
  final String host;

  /// Порт (по умолчанию 22).
  final int port;

  /// Пути из `-i` / `-o IdentityFile=...` (в порядке появления).
  final List<String> identityFiles;

  /// Опции, которые SolAgent не поддерживает и пропустил (для подсказки).
  final List<String> ignoredOptions;

  const SshCommandTarget({
    required this.host,
    this.username,
    this.port = 22,
    this.identityFiles = const [],
    this.ignoredOptions = const [],
  });

  @override
  String toString() =>
      'SshCommandTarget(user=$username, host=$host, port=$port, '
      'identityFiles=$identityFiles, ignoredOptions=$ignoredOptions)';
}

/// Парсер команды `ssh ...` (подмножество опций OpenSSH).
///
/// Поддерживает:
/// - `-l <user>` / `-l<user>`, `-p <port>` / `-p<port>`, `-i <file>`,
///   `-o User=...`, `-o Port=...`, `-o IdentityFile=...`;
/// - `user@host`, `host`, `host:port`, `ssh://user@host:port`;
/// - IPv6 в квадратных скобках: `ssh -l user [2001:db8::1]`;
/// - булевы флаги (`-4`, `-v`, `-t`, `-A`, …) — пропускаются;
/// - текст вокруг команды (например, «Для подключения используйте: ssh …»).
class SshCommandParser {
  SshCommandParser._();

  static const Set<String> _booleanFlags = {
    '4', '6', 'A', 'a', 'C', 'f', 'G', 'g', 'K', 'k', 'M', 'N', 'n', 'q', 's',
    'T', 't', 'V', 'v', 'X', 'x', 'Y', 'y',
  };

  /// Опции OpenSSH, которые принимают аргумент (значение или следующий токен).
  static const Set<String> _valueFlags = {
    'B', 'b', 'c', 'D', 'E', 'e', 'F', 'I', 'i', 'J', 'L', 'l', 'm', 'O', 'o',
    'P', 'p', 'Q', 'R', 'S', 'W', 'w',
  };

  /// Опции, которые SolAgent не поддерживает (аргумент пропускаем + warning).
  static const Map<String, String> _unsupportedValueFlags = {
    'J': '-J (jump host)',
    'L': '-L (port forwarding)',
    'R': '-R (port forwarding)',
    'D': '-D (dynamic forwarding)',
    'F': '-F (ssh config)',
    'W': '-W (stdio forwarding)',
  };

  /// Разобрать команду. Бросает [SshCommandParseException] при ошибке.
  static SshCommandTarget parse(String input) {
    final raw = input.trim();
    if (raw.isEmpty) {
      throw const SshCommandParseException(SshCommandError.empty);
    }

    // URI-форма (`ssh://user@host:port`) — не содержит бинарник `ssh`,
    // поэтому обрабатывается отдельно.
    final uriMatch =
        RegExp(r'ssh://\S+', caseSensitive: false).firstMatch(raw);
    if (uriMatch != null) {
      final tokens = _tokenize(raw.substring(uriMatch.start));
      final dest = _parseDestination(tokens.first);
      if (dest.host.isEmpty) {
        throw const SshCommandParseException(SshCommandError.noHost);
      }
      final ignored = <String>[];
      if (tokens.length > 1) {
        ignored.add(
          'удалённая команда (${tokens.skip(1).join(' ')}) игнорируется',
        );
      }
      return SshCommandTarget(
        username: dest.username,
        host: dest.host,
        port: dest.port ?? 22,
        identityFiles: const [],
        ignoredOptions: List.unmodifiable(ignored),
      );
    }

    // В тексте вокруг команды может встречаться слово «SSH» (например,
    // «…с помощью SSH используйте…: ssh -l serj IP»). Перебираем все вхождения
    // и берём первое, которое разбирается как команда.
    final matches =
        RegExp(r'\bssh(?:\.exe)?\b', caseSensitive: false).allMatches(raw);
    SshCommandParseException? firstError;
    var tried = false;
    for (final match in matches) {
      final tokens = _tokenize(raw.substring(match.start));
      if (tokens.isEmpty || !_isSshBinary(tokens.first)) continue;
      tried = true;
      try {
        return _parseTokens(tokens);
      } on SshCommandParseException catch (e) {
        firstError ??= e;
      }
    }
    throw firstError ??
        SshCommandParseException(
          tried ? SshCommandError.invalidCommand : SshCommandError.notSsh,
        );
  }

  /// Разобрать токены уже выделенной команды (первый токен — `ssh`).
  static SshCommandTarget _parseTokens(List<String> tokens) {
    String? username;
    int? port;
    final identityFiles = <String>[];
    final ignoredOptions = <String>[];
    final positional = <String>[];
    var endOfOptions = false;

    String requireValue(int index) {
      if (index + 1 >= tokens.length) {
        throw SshCommandParseException(
          SshCommandError.invalidCommand,
          'option ${tokens[index]} requires a value',
        );
      }
      return tokens[index + 1];
    }

    var i = 1;
    while (i < tokens.length) {
      final token = tokens[i];

      if (!endOfOptions && token == '--') {
        endOfOptions = true;
        i++;
        continue;
      }

      if (!endOfOptions && token.startsWith('-') && token.length > 1) {
        // Опции в OpenSSH идут до хоста назначения. Если хост уже встретился,
        // это, скорее всего, не команда (а текст вокруг неё) — отбраковываем.
        if (positional.isNotEmpty) {
          throw const SshCommandParseException(SshCommandError.invalidCommand);
        }
        final flag = token.substring(1, 2);
        final attached = token.length > 2 ? token.substring(2) : null;

        if (_booleanFlags.contains(flag) && attached == null) {
          i++;
          continue;
        }

        if (_unsupportedValueFlags.containsKey(flag)) {
          final value = attached ?? requireValue(i);
          if (attached == null) i++;
          ignoredOptions.add('${_unsupportedValueFlags[flag]} $value');
          i++;
          continue;
        }

        if (_valueFlags.contains(flag)) {
          final value = attached ?? requireValue(i);
          if (attached == null) i++;
          switch (flag) {
            case 'l':
              username = value;
              break;
            case 'p':
              port = _parsePort(value);
              break;
            case 'i':
              if (value.isNotEmpty) identityFiles.add(value);
              break;
            case 'o':
              _applyOption(
                value,
                onUser: (v) => username = v,
                onPort: (v) => port = _parsePort(v),
                onIdentityFile: (v) {
                  if (v.isNotEmpty) identityFiles.add(v);
                },
              );
              break;
          }
          i++;
          continue;
        }

        // Неизвестная опция — пропускаем (как безобидный флаг).
        i++;
        continue;
      }

      positional.add(token);
      i++;
    }

    if (positional.isEmpty) {
      throw const SshCommandParseException(SshCommandError.noHost);
    }

    if (positional.length > 1) {
      ignoredOptions.add(
        'удалённая команда (${positional.skip(1).join(' ')}) игнорируется',
      );
    }

    final parsed = _parseDestination(positional.first);
    if (parsed.host.isEmpty) {
      throw const SshCommandParseException(SshCommandError.noHost);
    }

    return SshCommandTarget(
      username: parsed.username ?? username,
      host: parsed.host,
      port: parsed.port ?? port ?? 22,
      identityFiles: List.unmodifiable(identityFiles),
      ignoredOptions: List.unmodifiable(ignoredOptions),
    );
  }

  /// Разобрать команду, вернуть `null` при любой ошибке.
  static SshCommandTarget? tryParse(String? input) {
    try {
      return parse(input ?? '');
    } on SshCommandParseException {
      return null;
    }
  }

  static bool _isSshBinary(String token) {
    return RegExp(r'(^|[/\\])ssh(\.exe)?$', caseSensitive: false)
        .hasMatch(token);
  }

  static int _parsePort(String value) {
    final port = int.tryParse(value.trim());
    if (port == null || port < 1 || port > 65535) {
      throw SshCommandParseException(SshCommandError.invalidPort, value);
    }
    return port;
  }

  static void _applyOption(
    String option, {
    required void Function(String) onUser,
    required void Function(String) onPort,
    required void Function(String) onIdentityFile,
  }) {
    final eq = option.indexOf('=');
    if (eq == -1) return;
    final value = option.substring(eq + 1).trim();
    if (value.isEmpty) return;
    switch (option.substring(0, eq).trim().toLowerCase()) {
      case 'user':
        onUser(value);
        break;
      case 'port':
        onPort(value);
        break;
      case 'identityfile':
        onIdentityFile(value);
        break;
    }
  }

  static ({String? username, String host, int? port}) _parseDestination(
    String token,
  ) {
    var value = token.trim();

    if (value.toLowerCase().startsWith('ssh://')) {
      final uri = Uri.tryParse(value);
      if (uri != null && uri.host.isNotEmpty) {
        return (
          username: uri.userInfo.isEmpty ? null : uri.userInfo,
          host: uri.host,
          port: uri.hasPort ? uri.port : null,
        );
      }
    }

    String? user;
    final at = value.lastIndexOf('@');
    if (at != -1) {
      user = value.substring(0, at);
      value = value.substring(at + 1);
      if (user.isEmpty) user = null;
    }

    if (value.startsWith('[') && value.endsWith(']')) {
      return (
        username: user,
        host: value.substring(1, value.length - 1),
        port: null,
      );
    }

    // host:port (не IPv6 — у IPv6 несколько двоеточий)
    final hostPort = RegExp(r'^([^:\[\]]+):(\d+)$').firstMatch(value);
    if (hostPort != null) {
      return (
        username: user,
        host: hostPort.group(1)!,
        port: _parsePort(hostPort.group(2)!),
      );
    }

    return (username: user, host: value, port: null);
  }

  /// Простая токенизация: пробелы разделяют, кавычки группируют.
  static List<String> _tokenize(String command) {
    final tokens = <String>[];
    final current = StringBuffer();
    String? quote;

    void flush() {
      if (current.isNotEmpty) {
        tokens.add(current.toString());
        current.clear();
      }
    }

    for (var i = 0; i < command.length; i++) {
      final ch = command[i];
      if (quote != null) {
        if (ch == quote) {
          quote = null;
        } else {
          current.write(ch);
        }
        continue;
      }
      if (ch == "'" || ch == '"') {
        quote = ch;
        continue;
      }
      if (ch == '\\' && i + 1 < command.length) {
        current.write(command[i + 1]);
        i++;
        continue;
      }
      if (ch.trim().isEmpty) {
        flush();
        continue;
      }
      current.write(ch);
    }
    flush();
    return tokens;
  }
}
