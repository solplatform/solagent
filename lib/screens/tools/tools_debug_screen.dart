import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../models/server_profile.dart';
import '../../ssh/ssh_client_service.dart';
import '../../tools/tool.dart';
import '../../tools/tool_executor.dart';
import '../../tools/trajectory_logger.dart';

/// Экран отладки инструментов — карточки для 7 tools.
class ToolsDebugScreen extends StatefulWidget {
  final ServerProfile profile;
  final SshClientService sshService;

  const ToolsDebugScreen({
    super.key,
    required this.profile,
    required this.sshService,
  });

  @override
  State<ToolsDebugScreen> createState() => _ToolsDebugScreenState();
}

class _ToolsDebugScreenState extends State<ToolsDebugScreen> {
  final _logger = TrajectoryLogger();
  late final _executor = ToolExecutor(widget.sshService, logger: _logger);

  // Состояние подключения
  SshConnectionState _connState = SshConnectionState.disconnected;

  // Данные карточек инструментов
  List<_ToolCardData> _cards = [];

  @override
  void initState() {
    super.initState();
    _connState = widget.sshService.state;
    widget.sshService.onStateChanged.listen((s) {
      if (mounted) setState(() => _connState = s);
    });
    _initCards();
  }

  void _initCards() {
    _cards = [
      _ToolCardData(
        tool: ToolRegistry.read_file_tool,
        controller: TextEditingController(text: '/etc/hostname'),
        isDangerous: false,
      ),
      _ToolCardData(
        tool: ToolRegistry.write_file_tool,
        controller: TextEditingController(),
        isDangerous: true,
      ),
      _ToolCardData(
        tool: ToolRegistry.systemctl_status_tool,
        controller: TextEditingController(text: 'ssh'),
        isDangerous: false,
      ),
      _ToolCardData(
        tool: ToolRegistry.systemctl_restart_tool,
        controller: TextEditingController(),
        isDangerous: true,
      ),
      _ToolCardData(
        tool: ToolRegistry.get_logs_tool,
        controller: TextEditingController(text: 'ssh'),
        isDangerous: false,
      ),
      _ToolCardData(
        tool: ToolRegistry.check_ports_tool,
        controller: TextEditingController(),
        isDangerous: false,
      ),
      _ToolCardData(
        tool: ToolRegistry.validate_config_tool,
        controller: TextEditingController(),
        isDangerous: false,
      ),
    ];
  }

  // Выполнение инструмента
  Future<void> _executeTool(_ToolCardData card) async {
    if (_connState != SshConnectionState.connected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Not connected to server'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => card.executing = true);

    try {
      final tool = card.tool;
      final argText = card.controller.text.trim();

      Map<String, dynamic> params;
      if (tool.name == 'check_ports') {
        params = {};
      } else if (tool.name == 'validate_config') {
        params = {};
      } else if (tool.name == 'read_file') {
        params = {'path': argText};
      } else if (tool.name == 'write_file') {
        params = {'path': argText, 'content': 'placeholder'};
      } else {
        params = {'service': argText};
      }

      // Опасные инструменты — HITL
      if (tool.isDangerous) {
        final command = _buildCommandPreview(tool, params);
        final approved = await _showHitlDialog(tool, params);
        if (!approved) {
          await _logger.logHitlDecision(
            tool: tool.name,
            command: command,
            approved: false,
          );
          setState(() => card.executing = false);
          return;
        }
        await _logger.logHitlDecision(
          tool: tool.name,
          command: command,
          approved: true,
        );
      }

      final result = await _executor.execute(tool, params);
      setState(() {
        card.executing = false;
        card.lastResult = result;
      });
    } catch (e) {
      setState(() {
        card.executing = false;
        card.lastResult = ToolResult(
          tool: card.tool,
          success: false,
          output: '',
          error: e.toString(),
          command: '',
          exitCode: null,
          duration: Duration.zero,
        );
      });
    }
  }

  /// Показать HITL-диалог для опасного инструмента
  Future<bool> _showHitlDialog(
    Tool tool,
    Map<String, dynamic> params,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final command = _buildCommandPreview(tool, params);

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.hitlDialogTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.hitlDialogCommandLabel,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            SelectableText(
              command,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.hitlDialogCancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.hitlDialogExecuteButton),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  String _buildCommandPreview(Tool tool, Map<String, dynamic> params) {
    switch (tool.name) {
      case 'read_file':
        return 'cat "${params['path']}"';
      case 'write_file':
        return 'cat > "${params['path']}" << \'SOLEOF\'\n${params['content']}\nSOLEOF';
      case 'systemctl_status':
        return 'systemctl status "${params['service']}"';
      case 'systemctl_restart':
        return 'systemctl restart "${params['service']}"';
      case 'get_logs':
        return 'journalctl -u "${params['service']}" -n 50 --no-pager';
      case 'check_ports':
        return 'ss -tlnp';
      case 'validate_config':
        return 'flexisip -t';
      default:
        return tool.name;
    }
  }

  @override
  void dispose() {
    for (final card in _cards) {
      card.controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.toolsDebugTitle),
        centerTitle: true,
      ),
      body: _connState != SshConnectionState.connected
          ? _buildDisconnected(l10n)
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _cards.length,
              itemBuilder: (ctx, index) => _ToolCard(
                data: _cards[index],
                l10n: l10n,
                onExecute: () => _executeTool(_cards[index]),
              ),
            ),
    );
  }

  Widget _buildDisconnected(AppLocalizations l10n) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.cloud_off, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          Text(
            'Connect to server first',
            style: TextStyle(color: Colors.grey[700]),
          ),
        ],
      ),
    );
  }
}

/// Данные одной карточки инструмента
class _ToolCardData {
  final Tool tool;
  final TextEditingController controller;
  final bool isDangerous;
  bool executing = false;
  ToolResult? lastResult;

  _ToolCardData({
    required this.tool,
    required this.controller,
    required this.isDangerous,
  });
}

/// Карточка инструмента в UI
class _ToolCard extends StatelessWidget {
  final _ToolCardData data;
  final AppLocalizations l10n;
  final VoidCallback onExecute;

  const _ToolCard({
    required this.data,
    required this.l10n,
    required this.onExecute,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Заголовок
            Row(
              children: [
                Icon(
                  data.isDangerous ? Icons.warning : Icons.check_circle,
                  color: data.isDangerous ? Colors.orange : Colors.green,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  data.tool.displayName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                if (data.isDangerous) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade100,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'DANGEROUS',
                      style: TextStyle(fontSize: 10, color: Colors.orange),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            // Поле ввода аргументов
            TextField(
              controller: data.controller,
              decoration: InputDecoration(
                labelText: l10n.toolsArgumentLabel,
                border: const OutlineInputBorder(),
                hintText: _getHint(data.tool),
                filled: data.executing,
                fillColor: data.executing ? Colors.grey.shade100 : null,
              ),
              enabled: !data.executing,
            ),
            const SizedBox(height: 12),

            // Кнопка выполнения
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: data.executing ? null : onExecute,
                icon: data.executing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow, size: 18),
                label: Text(
                  data.executing ? l10n.toolsRunning : l10n.toolsExecuteButton,
                ),
              ),
            ),
            // Результат
            if (data.lastResult != null) ...[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                l10n.toolsResultLabel,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              // Статус
              Row(
                children: [
                  Icon(
                    data.lastResult!.success
                        ? Icons.check_circle
                        : Icons.error,
                    size: 16,
                    color: data.lastResult!.success
                        ? Colors.green
                        : Colors.red,
                  ),
                  const SizedBox(width: 4),
                  Text(data.lastResult!.success ? 'OK' : 'FAIL'),
                  const SizedBox(width: 16),
                  Text(
                    '${l10n.toolsExitCodeLabel}: ${data.lastResult!.exitCode ?? "N/A"}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(width: 16),
                  Text(
                    '${l10n.toolsDurationLabel}: ${data.lastResult!.duration.inMilliseconds}ms',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // stdout
              if (data.lastResult!.output.isNotEmpty) ...[
                Text(
                  'stdout:',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.blue.shade700,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  data.lastResult!.output,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              // stderr
              if (data.lastResult!.error != null &&
                  data.lastResult!.error!.isNotEmpty) ...[
                Text(
                  'stderr:',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.red.shade700,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  data.lastResult!.error!,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  String _getHint(Tool tool) {
    switch (tool.name) {
      case 'read_file':
        return '/etc/hostname';
      case 'write_file':
        return 'path|content';
      case 'systemctl_status':
        return 'ssh';
      case 'systemctl_restart':
        return 'service_name';
      case 'get_logs':
        return 'ssh';
      case 'check_ports':
        return '(none)';
      case 'validate_config':
        return '(none)';
      default:
        return '';
    }
  }
}
