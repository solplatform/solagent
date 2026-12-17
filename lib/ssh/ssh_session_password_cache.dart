/// In-memory (session-only) кэш паролей SSH-серверов.
///
/// Пароли живут только в памяти процесса до перезапуска приложения:
/// ничего не пишется на диск и в secure storage. Нужен, чтобы при повторной
/// попытке установки ключа (ошибка сети/таймаут/сервер был выключен и т.п.)
/// пользователю не приходилось вводить пароль заново в рамках сеанса.
class SshSessionPasswordCache {
  SshSessionPasswordCache._();

  static final Map<String, String> _passwords = {};

  static String _keyFor({
    required String host,
    required int port,
    required String username,
  }) =>
      '$username@$host:$port';

  /// Запомнить пароль на время сеанса (пустой пароль игнорируется).
  static void put({
    required String host,
    required int port,
    required String username,
    required String password,
  }) {
    if (password.isEmpty) return;
    _passwords[_keyFor(host: host, port: port, username: username)] = password;
  }

  /// Получить пароль, введённый ранее в этом сеансе (или null).
  static String? get({
    required String host,
    required int port,
    required String username,
  }) =>
      _passwords[_keyFor(host: host, port: port, username: username)];

  /// Очистить кэш (например, при выходе/смене пользователя).
  static void clear() => _passwords.clear();
}

/// Черновик последнего заполнения диалога «Добавить сервер».
///
/// Тоже живёт только в памяти процесса до перезапуска приложения:
/// при повторном открытии диалога после ошибки установки ключа поля
/// (включая пароль) остаются заполненными в рамках сеанса.
class SshSessionAddServerDraft {
  SshSessionAddServerDraft._();

  static String? label;
  static String? host;
  static String? port;
  static String? username;
  static String? password;

  static void save({
    required String label,
    required String host,
    required String port,
    required String username,
    required String password,
  }) {
    SshSessionAddServerDraft.label = label;
    SshSessionAddServerDraft.host = host;
    SshSessionAddServerDraft.port = port;
    SshSessionAddServerDraft.username = username;
    SshSessionAddServerDraft.password = password;
  }

  static void clear() {
    label = null;
    host = null;
    port = null;
    username = null;
    password = null;
  }
}