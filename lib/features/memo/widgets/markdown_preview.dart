import 'package:flutter/material.dart';

import '../../../core/theme.dart';

/// A deliberately small, dependency-free Markdown renderer for memo previews.
/// Supported: headings, bullet/numbered lists, blockquotes, fenced code blocks,
/// horizontal rules, **bold**, *italic* and `inline code`.
class MarkdownPreview extends StatelessWidget {
  const MarkdownPreview({super.key, required this.source});

  final String source;

  static final RegExp _inlinePattern = RegExp(
    r'(\*\*[^*\n]+\*\*|`[^`\n]+`|\*[^*\n]+\*)',
  );

  @override
  Widget build(BuildContext context) {
    final text = source.trimRight();
    if (text.trim().isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Column(
          children: [
            Icon(Icons.preview_outlined, size: 38, color: Color(0xFF9AA0AA)),
            SizedBox(height: 8),
            Text('还没有内容可预览', style: TextStyle(color: kMutedText, fontSize: 13)),
          ],
        ),
      );
    }

    final lines = text.split('\n');
    final children = <Widget>[];
    var index = 0;
    final paragraph = <String>[];

    void flushParagraph() {
      if (paragraph.isEmpty) return;
      final joined = paragraph.join(' ');
      paragraph.clear();
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SelectableText.rich(
            TextSpan(
              style: const TextStyle(
                fontSize: 15,
                height: 1.7,
                color: Color(0xFF23272D),
              ),
              children: _parseInline(joined),
            ),
          ),
        ),
      );
    }

    while (index < lines.length) {
      final raw = lines[index];
      final line = raw.trimRight();
      final trimmed = line.trimLeft();

      if (trimmed.startsWith('```')) {
        flushParagraph();
        final buffer = <String>[];
        index++;
        while (index < lines.length &&
            !lines[index].trimLeft().startsWith('```')) {
          buffer.add(lines[index]);
          index++;
        }
        if (index < lines.length) index++;
        children.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F6F8),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: kCardBorder),
            ),
            child: SelectableText(
              buffer.join('\n'),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.5,
                color: Color(0xFF2D333B),
              ),
            ),
          ),
        );
        continue;
      }

      // Trim trailing closing hashes from ATX headings.
      final heading = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(trimmed);
      if (heading != null) {
        flushParagraph();
        final level = heading.group(1)!.length;
        final content = heading
            .group(2)!
            .replaceFirst(RegExp(r'\s+#+\s*$'), '')
            .trim();
        final size = switch (level) {
          1 => 24.0,
          2 => 21.0,
          3 => 18.0,
          4 => 16.0,
          _ => 15.0,
        };
        children.add(
          Padding(
            padding: EdgeInsets.only(top: level == 1 ? 4 : 8, bottom: 9),
            child: SelectableText.rich(
              TextSpan(
                style: TextStyle(
                  fontSize: size,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                  color: const Color(0xFF1B1F24),
                ),
                children: _parseInline(content),
              ),
            ),
          ),
        );
        index++;
        continue;
      }

      if (RegExp(r'^\s*([-*_])\s*\1\s*\1[\s\-*_]*$').hasMatch(trimmed)) {
        flushParagraph();
        children.add(
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(),
          ),
        );
        index++;
        continue;
      }

      if (trimmed.startsWith('> ')) {
        flushParagraph();
        final quote = <String>[];
        while (index < lines.length &&
            lines[index].trimLeft().startsWith('> ')) {
          quote.add(lines[index].trimLeft().substring(2));
          index++;
        }
        children.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: kAccent, width: 3)),
              color: Color(0xFFF7F9FC),
            ),
            child: SelectableText.rich(
              TextSpan(
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.6,
                  color: Color(0xFF4A5260),
                ),
                children: _parseInline(quote.join('\n')),
              ),
            ),
          ),
        );
        continue;
      }

      final bullet = RegExp(r'^([-*+])\s+(.*)$').firstMatch(trimmed);
      if (bullet != null) {
        flushParagraph();
        final items = <String>[];
        while (index < lines.length) {
          final match = RegExp(r'^[-*+]\s+(.*)$')
              .firstMatch(lines[index].trimLeft());
          if (match == null) break;
          items.add(match.group(1)!);
          index++;
        }
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 7, right: 10),
                          child: Icon(Icons.circle, size: 5, color: kMutedText),
                        ),
                        Expanded(
                          child: SelectableText.rich(
                            TextSpan(
                              style: const TextStyle(
                                fontSize: 15,
                                height: 1.65,
                                color: Color(0xFF23272D),
                              ),
                              children: _parseInline(item),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
        continue;
      }

      final numbered = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(trimmed);
      if (numbered != null) {
        flushParagraph();
        final items = <({String number, String text})>[];
        while (index < lines.length) {
          final match = RegExp(r'^(\d+)[.)]\s+(.*)$')
              .firstMatch(lines[index].trimLeft());
          if (match == null) break;
          items.add((number: match.group(1)!, text: match.group(2)!));
          index++;
        }
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 28,
                          child: Text(
                            '${item.number}.',
                            style: const TextStyle(
                              fontSize: 15,
                              height: 1.65,
                              color: kMutedText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Expanded(
                          child: SelectableText.rich(
                            TextSpan(
                              style: const TextStyle(
                                fontSize: 15,
                                height: 1.65,
                                color: Color(0xFF23272D),
                              ),
                              children: _parseInline(item.text),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
        continue;
      }

      if (trimmed.isEmpty) {
        flushParagraph();
        children.add(const SizedBox(height: 4));
      } else {
        paragraph.add(trimmed);
      }
      index++;
    }
    flushParagraph();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  List<InlineSpan> _parseInline(String text) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _inlinePattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final token = match.group(1)!;
      if (token.startsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      } else if (token.startsWith('`')) {
        spans.add(
          TextSpan(
            text: ' ${token.substring(1, token.length - 1)} ',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 13.5,
              backgroundColor: Color(0xFFEEF1F5),
            ),
          ),
        );
      } else if (token.startsWith('*')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      } else {
        spans.add(TextSpan(text: token));
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return spans;
  }
}
