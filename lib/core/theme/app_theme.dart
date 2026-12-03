import 'package:flutter/material.dart';

/// Готовые темы для приложения.
abstract final class AppTheme {
  // Светлая тема
  static ThemeData get light => ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1976D2),
        brightness: Brightness.light,
        inputDecorationTheme: const InputDecorationTheme(
          filled: false,
          border: UnderlineInputBorder(),
        ),
        dropdownMenuTheme: const DropdownMenuThemeData(
          menuStyle: MenuStyle(alignment: AlignmentDirectional.centerStart),
        ),
      );

  // Тёмная тема
  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF90CAF9),
        brightness: Brightness.dark,
        inputDecorationTheme: const InputDecorationTheme(
          filled: false,
          border: UnderlineInputBorder(),
        ),
        dropdownMenuTheme: const DropdownMenuThemeData(
          menuStyle: MenuStyle(alignment: AlignmentDirectional.centerStart),
        ),
      );
}
