import '../execution/server_command_runner.dart';

/// Пишет журнал действий в `~/.solagent/actions.log` на сервере.
///
/// Журнал используется для поддержки уже установленного продукта:
/// по нему видно, какие операции и когда выполнялись на сервере.
class ServerActionLogger {
  final ServerCommandRunner runner;

  ServerActionLogger(this.runner);

  Future<void> log({
    required String action,
    required String status,
    String? detail,
  }) async {
    final timestamp = DateTime.now().toUtc().toIso8601String();
    final cleanDetail = (detail ?? '')
        .replaceAll('\r', ' ')
        .replaceAll('\n', ' ')
        .trim();
    final line = detail == null || cleanDetail.isEmpty
        ? '$timestamp | $action | $status'
        : '$timestamp | $action | $status | $cleanDetail';
    final quoted = "'${line.replaceAll("'", "'\\''")}'";
    try {
      await runner.run(
        "mkdir -p ~/.solagent && printf '%s\\n' $quoted >> ~/.solagent/actions.log",
      );
    } catch (_) {
      // Журналирование не должно ломать основную операцию.
    }
  }
}
