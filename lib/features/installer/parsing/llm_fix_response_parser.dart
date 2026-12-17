import 'dart:convert';

import '../models/llm_fix_decision.dart';

/// Парсер ответа LLM на fix-запрос: `{"action": ..., "fixed_command": ..., "reason": ...}`.
///
/// Сначала пробует строгий JSON, затем — терпимое извлечение полей
/// (одиночные кавычки, невалидные экранирования от слабых моделей).
class LlmFixResponseParser {
  LlmFixDecision parse(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll('```json', '')
        .replaceAll('```', '')
        .trim();

    final jsonStart = cleaned.indexOf('{');
    final jsonEnd = cleaned.lastIndexOf('}');
    if (jsonStart >= 0 && jsonEnd > jsonStart) {
      try {
        final data = jsonDecode(
          cleaned.substring(jsonStart, jsonEnd + 1),
        );
        if (data is Map<String, dynamic>) {
          return LlmFixDecision(
            action: LlmFixDecision.parseAction(data['action'] as String?),
            fixedCommand: (data['fixed_command'] as String? ?? '').trim(),
            reason: (data['reason'] as String? ?? 'No reason provided').trim(),
          );
        }
      } catch (_) {
        // fallback ниже
      }
    }

    final actionRaw = _extractField(cleaned, 'action');
    final fixedCommand = _extractField(cleaned, 'fixed_command') ?? '';
    final reason = _extractField(cleaned, 'reason') ?? 'No reason provided';
    return LlmFixDecision(
      action: LlmFixDecision.parseAction(actionRaw),
      fixedCommand: fixedCommand.trim(),
      reason: reason.trim(),
    );
  }

  String? _extractField(String text, String field) {
    final pattern = RegExp(
      "(?:\"$field\"|'$field')\\s*:\\s*(?:\"((?:\\\\.|[^\"])*)\"|'((?:\\\\.|[^'])*)')",
      dotAll: true,
    );
    final m = pattern.firstMatch(text);
    if (m == null) return null;
    final raw = m.group(1) ?? m.group(2) ?? '';
    return _unescape(raw);
  }

  String _unescape(String raw) {
    return raw
        .replaceAll(r'\"', '"')
        .replaceAll(r"\'", "'")
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\r', '\r')
        .replaceAll(r'\t', '\t')
        .replaceAll(r'\\', '\\');
  }
}
