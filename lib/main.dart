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

  // Инициализация: всегда обеспечиваем наличие домена "Без RAG"
  await DomainStore().ensureNoRagDomain();

  // Инициализация: создать дефолтный домен, если список пуст
  await DomainStore().ensureDefaultDomain();

  runApp(
    ProviderScope(
      child: App(openSettings: openSettings),
    ),
  );
}
