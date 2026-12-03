import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

/// Точка входа приложения SolAgent.
///
/// Обёртка ProviderScope для Riverpod.
///
/// Флаги запуска:
///   --dart-define=OPEN_SETTINGS=true — сразу открыть экран настроек (для тестирования)
void main() {
  const rawDefine = String.fromEnvironment('OPEN_SETTINGS');
  const openSettings = rawDefine == 'true';

  runApp(
    ProviderScope(
      child: App(openSettings: openSettings),
    ),
  );
}
