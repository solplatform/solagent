import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Текст с автоматически определяемыми кликабельными ссылками `http(s)://…`.
///
/// Используется в сообщениях установщика (About/Overview, финальная справка),
/// чтобы ссылки на документацию/репозитории можно было открыть нажатием.
class LinkifiedText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  const LinkifiedText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
  });

  @override
  State<LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<LinkifiedText> {
  static final _urlPattern = RegExp(r'https?://[^\s<>()]+');

  final List<TapGestureRecognizer> _recognizers = [];
  TextSpan? _cachedSpan;
  String? _cachedText;
  TextStyle? _cachedStyle;
  Color? _cachedLinkColor;

  @override
  void didUpdateWidget(covariant LinkifiedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || oldWidget.style != widget.style) {
      _cachedSpan = null;
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  TextSpan _span(BuildContext context) {
    final linkColor = Theme.of(context).colorScheme.primary;
    if (_cachedSpan != null &&
        _cachedText == widget.text &&
        _cachedStyle == widget.style &&
        _cachedLinkColor == linkColor) {
      return _cachedSpan!;
    }

    _disposeRecognizers();
    _cachedText = widget.text;
    _cachedStyle = widget.style;
    _cachedLinkColor = linkColor;

    final baseStyle = widget.style;
    final linkStyle = (baseStyle ?? const TextStyle()).copyWith(
      color: linkColor,
      decoration: TextDecoration.underline,
    );

    final spans = <InlineSpan>[];
    var lastIndex = 0;
    for (final match in _urlPattern.allMatches(widget.text)) {
      var url = match.group(0)!;
      var end = match.end;
      // Отрезаем пунктуацию, которая не является частью URL.
      while (url.isNotEmpty && '.,;:!?'.contains(url[url.length - 1])) {
        url = url.substring(0, url.length - 1);
        end--;
      }

      if (match.start > lastIndex) {
        spans.add(TextSpan(text: widget.text.substring(lastIndex, match.start)));
      }

      final recognizer = TapGestureRecognizer()
        ..onTap = () => _openUrl(url);
      _recognizers.add(recognizer);
      spans.add(TextSpan(
        text: url,
        style: linkStyle,
        recognizer: recognizer,
      ));
      lastIndex = end;
    }
    if (lastIndex < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(lastIndex)));
    }

    _cachedSpan = TextSpan(style: baseStyle, children: spans);
    return _cachedSpan!;
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) {
        await launchUrl(uri);
      }
    } catch (e) {
      debugPrint('[LinkifiedText] failed to open $url: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      _span(context),
      textAlign: widget.textAlign,
    );
  }
}
