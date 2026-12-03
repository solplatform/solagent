import 'ssh_errors.dart';

/// Результат bootstrap-установки SSH-ключа.
///
/// UI-слой использует этот класс для отображения результатов
/// без необходимости ловить сырые исключения.
class SshBootstrapResult {
  /// Успешна ли установка
  final bool success;

  /// Код ошибки (null если success == true)
  final SshErrorCode? errorCode;

  /// Локализованный заголовок ошибки (из AppLocalizations)
  final String? errorTitle;

  /// Детальное сообщение об ошибке (rawMessage)
  final String? errorMessage;

  const SshBootstrapResult._({
    required this.success,
    this.errorCode,
    this.errorTitle,
    this.errorMessage,
  });

  /// Успешный результат
  factory SshBootstrapResult.success() {
    return const SshBootstrapResult._(success: true);
  }

  /// Результат ошибки (для UI-отображения с заголовком)
  factory SshBootstrapResult.error({
    required SshErrorCode code,
    required String errorTitle,
    String? errorMessage,
  }) {
    return SshBootstrapResult._(
      success: false,
      errorCode: code,
      errorTitle: errorTitle,
      errorMessage: errorMessage,
    );
  }

  /// Результат ошибки (внутренний, без заголовка — UI мапит код сам)
  factory SshBootstrapResult.failure({
    required SshErrorCode code,
    String? message,
  }) {
    return SshBootstrapResult._(
      success: false,
      errorCode: code,
      errorMessage: message,
    );
  }
}
