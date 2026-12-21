import '../../ssh/ssh_client_service.dart';
import '../models/command_result.dart';

/// Абстракция выполнения команд на сервере.
///
/// Используется доменными операциями (установка, настройка, удаление),
/// чтобы они не зависели от конкретного SSH-клиента и легко тестировались.
abstract class ServerCommandRunner {
  Future<CommandResult> run(String command);

  /// Проверить, выполняется ли подключение под root.
  Future<bool> isRoot();
}

/// Реализация [ServerCommandRunner] поверх [SshClientService].
class SshServerCommandRunner implements ServerCommandRunner {
  final SshClientService _ssh;

  SshServerCommandRunner(this._ssh);

  @override
  Future<CommandResult> run(String command) async {
    final result = await _ssh.runCommand(command);
    return CommandResult(
      stdout: result.stdout,
      stderr: result.stderr,
      exitCode: result.exitCode ?? -1,
    );
  }

  @override
  Future<bool> isRoot() async {
    try {
      final result = await run('whoami');
      return result.success && result.stdout.trim() == 'root';
    } catch (_) {
      return false;
    }
  }
}
