/// Коды ошибок SSH-модуля.
///
/// Каждый UI-слой мапит код на AppLocalizations-ключ.
/// Внешние ошибки (external) передаются как rawMessage без перевода.
enum SshErrorCode {
  /// Ключ хоста не доверен (first connection)
  hostKeyNotTrusted,

  /// Ключ хоста не совпадает с сохранённым
  hostKeyMismatch,

  /// Соединение не установлено
  connectionFailed,

  /// Ошибка аутентификации (неверный логин/пароль/ключ)
  authFailed,

  /// SSH-ключ не найден в хранилище
  keyNotFound,

  /// Bootstrap: общая ошибка (сервер не принимает пароль, неизвестная ошибка)
  bootstrapFailed,

  /// Bootstrap: неверный пароль
  bootstrapAuthFailed,

  /// Bootstrap: проверка входа по ключу не удалась
  bootstrapVerifyFailed,

  /// Bootstrap: пароль не введён
  passwordRequired,

  /// Bootstrap: сервер не поддерживает аутентификацию по паролю
  bootstrapServerNoPasswordAuth,

  /// Внешняя ошибка (не SSH-модуля) — message показывается как есть
  external,

  /// На Linux не установлен libsecret (GNOME Keyring / KWallet)
  libsecretNotInstalled,

  /// Команда не завершилась за отведённое время
  timeout,
}

/// Базовый класс исключений SSH-модуля.
///
/// Содержит [code] для маппинга на локализации и опциональный [rawMessage]
/// для отладки / внешних ошибок. [toString] возвращает код и rawMessage,
/// но UI-слой никогда не использует toString — только AppLocalizations.
abstract class SshException implements Exception {
  final SshErrorCode code;
  final String? rawMessage;

  const SshException({
    required this.code,
    this.rawMessage,
  });

  @override
  String toString() {
    if (rawMessage != null) {
      return 'SshException($code): $rawMessage';
    }
    return 'SshException($code)';
  }
}

/// Ошибка подключения к SSH-серверу.
class SshConnectionException extends SshException {
  const SshConnectionException({
    required super.code,
    super.rawMessage,
  });
}

/// Ошибка хранилища SSH-ключей (secure storage).
///
/// На Linux может возникать при отсутствии libsecret (GNOME Keyring / KWallet).
class SshKeyStorageException extends SshException {
  const SshKeyStorageException({
    required super.code,
    super.rawMessage,
  });
}

/// Ошибка хранилища ключей хоста (host key store).
class HostKeyStoreException extends SshException {
  const HostKeyStoreException({
    required super.code,
    super.rawMessage,
  });
}

/// Ошибка bootstrap-установки SSH-ключа по паролю.
class SshBootstrapException extends SshException {
  const SshBootstrapException({
    required super.code,
    super.rawMessage,
  });
}
