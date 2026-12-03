import 'package:flutter/material.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';

/// Готовые темы для приложения.
///
/// Использует FlexColorScheme v8 для согласованных цветов.
abstract final class AppTheme {
  // Светлая тема
  static ThemeData get light => FlexThemeData.light(
        colors: const FlexSchemeColor(
          primary: Color(0xFF1976D2),
          secondary: Color(0xFF2196F3),
          secondaryContainer: Color(0xFFBBDEFB),
          tertiary: Color(0xFF03A9F4),
          error: Color(0xFFD32F2F),
        ),
        surfaceMode: FlexSurfaceMode.highSurfaceLowScaffold,
        blendLevel: 10,
        subThemesData: const FlexSubThemesData(
          fabUseShape: true,
          inputDecoratorIsFilled: false,
          inputDecoratorBorderType: FlexInputBorderType.underline,
          alignedDropdown: true,
        ),
        visualDensity: FlexColorScheme.comfortablePlatformDensity,
        useMaterial3: true,
      );

  // Тёмная тема
  static ThemeData get dark => FlexThemeData.dark(
        colors: const FlexSchemeColor(
          primary: Color(0xFF90CAF9),
          secondary: Color(0xFF64B5F6),
          secondaryContainer: Color(0xFF1A237E),
          tertiary: Color(0xFF4FC3F7),
          error: Color(0xFFEF5350),
        ),
        surfaceMode: FlexSurfaceMode.highSurfaceLowScaffold,
        blendLevel: 15,
        subThemesData: const FlexSubThemesData(
          fabUseShape: true,
          inputDecoratorIsFilled: false,
          inputDecoratorBorderType: FlexInputBorderType.underline,
          alignedDropdown: true,
        ),
        visualDensity: FlexColorScheme.comfortablePlatformDensity,
        useMaterial3: true,
      );
}
