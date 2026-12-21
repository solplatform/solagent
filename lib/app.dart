import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:sol_agent/l10n/app_localizations.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/theme/locale_provider.dart';
import 'data/active_domain_store.dart';
import 'features/update/app_update_dialog.dart';
import 'services/app_update_service.dart';

/// Приложение SolAgent.
class App extends ConsumerStatefulWidget {
  const App({super.key, this.openSettings = false});

  final bool openSettings;

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  late final GoRouter _router;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  bool _updateCheckRunning = false;
  bool _updateDialogShowing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _router = AppRouter.create(
      openSettings: widget.openSettings,
      navigatorKey: _navigatorKey,
    );
    // Инициализируем activeDomainStateProvider, чтобы ragStatusProvider
    // получил начальное значение и ref.listen сработал
    ref.read(refreshActiveDomainProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkForAppUpdate());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkForAppUpdate();
    }
  }

  Future<void> _checkForAppUpdate() async {
    if (_updateCheckRunning || _updateDialogShowing) return;
    _updateCheckRunning = true;
    try {
      final result = await AppUpdateService.instance.check();
      if (!mounted || result.status != AppUpdateStatus.updateAvailable) return;
      final navContext = _navigatorKey.currentContext;
      if (navContext == null || !navContext.mounted) return;
      _updateDialogShowing = true;
      await showAppUpdateAvailableDialog(navContext, result);
    } catch (e) {
      debugPrint('[AppUpdate] startup check failed: $e');
    } finally {
      _updateCheckRunning = false;
      _updateDialogShowing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final appLocale = ref.watch(localeProvider);

    return MaterialApp.router(
      key: ValueKey(appLocale),
      routerConfig: _router,

      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,

      // Передаём выбранный язык напрямую.
      // appLocale == null → Flutter подхватит системный язык.
      locale: appLocale,

      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,

      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        return Stack(
          children: [
            child ?? const SizedBox(),
            if (kDebugMode)
              Positioned(
                left: 0,
                bottom: 0,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: Colors.green,
                  child: const Text(
                    'DEBUG',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
