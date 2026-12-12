import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/domain_store.dart';

/// Точка входа приложения SolAgent.
///
/// Обёртка ProviderScope для Riverpod.
///
/// Флаги запуска:
///   --dart-define=OPEN_SETTINGS=true — сразу открыть экран настроек (для тестирования)
void main() async {
  // Binding must be initialized before any plugin calls (SharedPreferences, etc.)
  WidgetsFlutterBinding.ensureInitialized();

  const rawDefine = String.fromEnvironment('OPEN_SETTINGS');
  const openSettings = rawDefine == 'true';

  // Инициализация: создать оба начальных домена при первом запуске
  await DomainStore().ensureInitialDomains();

  runApp(
    ProviderScope(
      child: App(openSettings: openSettings),
    ),
  );
}
