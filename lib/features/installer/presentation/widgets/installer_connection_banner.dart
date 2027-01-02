import 'package:flutter/material.dart';

import '../../../../domain_ops/connection/server_connection_controller.dart';
import '../../../../l10n/l10n.dart';
import '../../../../ssh/ssh_client_service.dart';

/// Баннер состояния SSH-подключения на экране установки.
class InstallerConnectionBanner extends StatelessWidget {
  final ServerConnectionController connection;
  final VoidCallback onRetry;

  const InstallerConnectionBanner({
    super.key,
    required this.connection,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = connection.state;

    String text;
    IconData icon;
    Color color;
    switch (state) {
      case SshConnectionState.connecting:
        text = l10n.bannerConnecting;
        icon = Icons.sync;
        color = Colors.orange;
      case SshConnectionState.error:
        text = l10n.bannerConnectionError(connection.error ?? 'unknown');
        icon = Icons.error_outline;
        color = theme.colorScheme.error;
      case SshConnectionState.disconnected:
        text = l10n.bannerDisconnected;
        icon = Icons.link_off;
        color = theme.colorScheme.onSurfaceVariant;
      case SshConnectionState.connected:
        return const SizedBox.shrink();
    }

    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: 12, color: color),
              ),
            ),
            if (state != SshConnectionState.connecting)
              TextButton(
                onPressed: onRetry,
                child: Text(l10n.installerRetryButton),
              ),
          ],
        ),
      ),
    );
  }
}
