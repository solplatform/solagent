import 'package:flutter/material.dart';

/// Вспомогательный класс для информации о статусе шага установки.
class StepStatusInfo {
  final Color color;
  final IconData icon;
  final String text;
  final bool isDone;
  const StepStatusInfo({
    required this.color,
    required this.icon,
    required this.text,
    required this.isDone,
  });
}
