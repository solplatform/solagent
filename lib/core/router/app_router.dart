import 'package:go_router/go_router.dart';

import '../../features/settings/settings_screen.dart';
import '../../features/chat/chat_screen.dart';

/// Настройка навигации через GoRouter.
abstract final class AppRouter {
  static GoRouter create({bool openSettings = false}) {
    return GoRouter(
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
          path: '/settings',
          name: 'settings',
          builder: (context, state) => const SettingsScreen(),
        ),
      ],
    );
  }
}
