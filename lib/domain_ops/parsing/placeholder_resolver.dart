/// Работа с плейсхолдерами вида `<domain>`, `<app-password>` в командах и текстах.
class PlaceholderResolver {
  static final _pattern = RegExp(r'<([a-zA-Z][a-zA-Z0-9_-]*)>');

  /// Имена плейсхолдеров в порядке появления (без дублей).
  List<String> names(String text) {
    final result = <String>[];
    final seen = <String>{};
    for (final m in _pattern.allMatches(text)) {
      final name = m.group(1)!;
      if (seen.add(name)) result.add(name);
    }
    return result;
  }

  /// Заменить только уже известные плейсхолдеры (без запросов пользователю).
  String substituteKnown(String text, Map<String, String> values) {
    var result = text;
    for (final entry in values.entries) {
      result = result.replaceAll('<${entry.key}>', entry.value);
    }
    return result;
  }

  /// Заменить все плейсхолдеры, запросив отсутствующие через [ask].
  Future<String> resolveAll(
    String text,
    Future<String> Function(String rawName) ask,
  ) async {
    final found = names(text);
    if (found.isEmpty) return text;
    var result = text;
    for (final name in found) {
      final value = await ask(name);
      result = result.replaceAll('<$name>', value);
    }
    return result;
  }
}
