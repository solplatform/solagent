import 'package:flutter/material.dart';
import 'command_block_widget.dart';

/// Парсит markdown-контент сообщения на сегменты: текст и code blocks.
///
/// Рендерит каждый сегмент соответствующим образом:
/// - Обычный текст — SelectableText с базовым форматированием
/// - Code blocks — CommandBlockWidget с кнопкой Copy
class FormattedMessageWidget extends StatelessWidget {
  /// Полный текст сообщения (markdown).
  final String content;

  /// Цвет текста.
  final Color textColor;

  /// Если true — показать кнопку Execute в code blocks.
  final bool showExecuteButton;

  /// Callback при нажатии "Execute" (для informational-ответов).
  final VoidCallback? onExecute;

  const FormattedMessageWidget({
    super.key,
    required this.content,
    required this.textColor,
    this.showExecuteButton = false,
    this.onExecute,
  });

  @override
  Widget build(BuildContext context) {
    final segments = _parseMarkdown(content);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: segments.map((seg) {
        switch (seg.type) {
          case _SegmentType.text:
            return Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: SelectableText(
                seg.text,
                style: TextStyle(
                  color: textColor,
                  fontSize: 15,
                  height: 1.4,
                ),
              ),
            );
          case _SegmentType.codeBlock:
            return CommandBlockWidget(
              language: seg.language ?? 'bash',
              command: seg.text,
              showExecuteButton: showExecuteButton,
              onExecute: onExecute,
            );
        }
      }).toList(),
    );
  }
}

/// Результат парсинга одного сегмента.
class _ParsedSegment {
  final _SegmentType type;
  final String text;
  final String? language;

  const _ParsedSegment({
    required this.type,
    required this.text,
    this.language,
  });
}

enum _SegmentType { text, codeBlock }

/// Парсит markdown-строку на список сегментов.
///
/// Ищет fenced code blocks вида:
/// ```bash
/// command here
/// ```
///
/// Всё остальное — обычный текст.
List<_ParsedSegment> _parseMarkdown(String markdown) {
  final segments = <_ParsedSegment>[];
  final lines = markdown.split('\n');
  final buffer = <String>[];
  var inCodeBlock = false;
  String? codeLang;
  final codeBuffer = <String>[];

  void flushText() {
    if (buffer.isNotEmpty) {
      final text = buffer.join('\n').trim();
      if (text.isNotEmpty) {
        segments.add(_ParsedSegment(type: _SegmentType.text, text: text));
      }
      buffer.clear();
    }
  }

  void flushCode() {
    if (codeBuffer.isNotEmpty) {
      final text = codeBuffer.join('\n').trim();
      if (text.isNotEmpty) {
        segments.add(_ParsedSegment(
          type: _SegmentType.codeBlock,
          text: text,
          language: codeLang,
        ));
      }
      codeBuffer.clear();
      codeLang = null;
    }
  }

  for (final line in lines) {
    final trimmed = line.trim();

    if (trimmed.startsWith('```')) {
      // Начало/конец code block
      if (!inCodeBlock) {
        flushText();
        inCodeBlock = true;
        // Извлекаем язык: ```bash → bash
        final langPart = trimmed.substring(3).trim();
        codeLang = langPart.isEmpty ? null : langPart;
      } else {
        flushCode();
        inCodeBlock = false;
      }
    } else if (inCodeBlock) {
      codeBuffer.add(line);
    } else {
      buffer.add(line);
    }
  }

  // Если блок не закрыт — считаем как текст
  if (inCodeBlock) {
    flushText();
  } else {
    flushText();
  }

  return segments;
}
