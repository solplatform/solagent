import '../../ssh/ssh_client_service.dart';
import '../../models/server_profile.dart';

/// Результат настройки NOPASSWD
class NopasswdResult {
  final bool success;
  final bool isRoot;
  final String? message;

  const NopasswdResult({
    required this.success,
    required this.isRoot,
    this.message,
  });

  const NopasswdResult.skippedRoot()
      : success = true, isRoot = true, message = 'root';
  const NopasswdResult.success({this.message})
      : success = true, isRoot = false;
  const NopasswdResult.failure({this.message})
      : success = false, isRoot = false;
}

/// Сервис настройки NOPASSWD для пользователей.
class ServerNopasswdService {
  final SshClientService sshService;
  const ServerNopasswdService({required this.sshService});

  /// Настроить NOPASSWD для пользователя профиля
  Future<NopasswdResult> configure({
    required ServerProfile profile,
    required String password,
  }) async {
    try {
      await sshService.connectWithPassword(
        profile, password,
        onUnknownHostKey: (_) async => true,
      );

      final whoamiResult = await sshService.runCommand('whoami');
      final isRoot = whoamiResult.stdout.trim() == 'root';

      if (isRoot) {
        await sshService.dispose();
        return const NopasswdResult.skippedRoot();
      }

      final sudoUser = profile.username;
      final nopasswdCmd =
          'echo "$sudoUser ALL=(ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/solagent-nopasswd && sudo chmod 440 /etc/sudoers.d/solagent-nopasswd';
      final nopasswdResult = await sshService.runCommand(nopasswdCmd);

      await sshService.dispose();

      if (nopasswdResult.exitCode == 0) {
        return const NopasswdResult.success();
      }
      return const NopasswdResult.failure();
    } catch (e) {
      try { await sshService.dispose(); } catch (_) {}
      return const NopasswdResult.failure();
    }
  }
}