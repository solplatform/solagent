import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/settings/settings_screen.dart';
import '../../features/chat/chat_screen.dart';
import '../../features/installer/presentation/installer_screen.dart';
import '../../screens/chat/agent_chat_screen.dart';
import '../../screens/help/help_screen.dart';
import '../../screens/servers/servers_screen.dart';
import '../../ssh/host_key_store.dart';
import '../../ssh/key_storage.dart';
import '../../data/server_profile_store.dart';
import '../../models/server_profile.dart';

/// Экземпляры SSH-зависимостей для передачи в экраны
final _keyStorage = SshKeyStorage();
final _hostKeyStore = HostKeyStore();
final _profileStore = ServerProfileStore();

/// Настройка навигации через GoRouter.
abstract final class AppRouter {
  static GoRouter create({
    bool openSettings = false,
    GlobalKey<NavigatorState>? navigatorKey,
  }) {
    return GoRouter(
      navigatorKey: navigatorKey,
      initialLocation: openSettings ? '/settings' : '/',
      redirect: (context, state) {
        // Если флаг открыт настроек — всегда настраиваемся при первой навигации на '/'
        if (openSettings && state.matchedLocation == '/') {
          return '/settings';
        }
        return null;
      },
      debugLogDiagnostics: true,
      routes: [
        GoRoute(
          path: '/',
          name: 'home',
          builder: (context, state) => const ChatScreen(),
        ),
        GoRoute(
          path: '/servers',
          name: 'servers',
          builder: (context, state) => ServersScreen(
            keyStorage: _keyStorage,
            hostKeyStore: _hostKeyStore,
            profileStore: _profileStore,
          ),
        ),
        GoRoute(
          path: '/settings',
          name: 'settings',
          builder: (context, state) => const SettingsScreen(),
        ),
        GoRoute(
          path: '/help',
          name: 'help',
          builder: (context, state) => const HelpScreen(),
        ),
        GoRoute(
          path: '/servers/chat',
          name: 'agentChat',
          builder: (context, state) {
            final profile = state.extra as ServerProfile;
            return AgentChatScreen(
              profile: profile,
              keyStorage: _keyStorage,
              hostKeyStore: _hostKeyStore,
            );
          },
        ),
        GoRoute(
          path: '/servers/install',
          name: 'installer',
          builder: (context, state) {
            final profile = state.extra as ServerProfile;
            return InstallerScreen(
              profile: profile,
              keyStorage: _keyStorage,
              hostKeyStore: _hostKeyStore,
            );
          },
        ),
      ],
    );
  }
}
