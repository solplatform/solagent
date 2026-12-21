/// Извлекает shell-команды из fenced-блоков ```bash / ```sh / ```shell
/// в текстах RAG-чанков.
///
/// Учитываются только блоки верхнего уровня (строка начинается с ```),
/// поэтому примеры внутри цитат (`> ```bash`) игнорируются — это
/// необязательные примечания, а не шаги установки.
class MarkdownCommandExtractor {
  static final _fenceStart = RegExp(r'^```(?:bash|sh|shell)\s*$');
  static final _fenceEnd = RegExp(r'^```\s*$');

  List<String> extract(Iterable<String> chunks) {
    final commands = <String>[];
    for (final chunk in chunks) {
      final lines = chunk.replaceAll('\r\n', '\n').split('\n');
      var i = 0;
      while (i < lines.length) {
        final line = lines[i].trimRight();
        if (_fenceStart.hasMatch(line)) {
          final buffer = <String>[];
          i++;
          while (i < lines.length && !_fenceEnd.hasMatch(lines[i].trimRight())) {
            buffer.add(lines[i]);
            i++;
          }
          final command = buffer.join('\n').trim();
          if (command.isNotEmpty) {
            commands.add(command);
          }
        }
        i++;
      }
    }
    return commands;
  }
}
