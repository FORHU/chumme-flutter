import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';

/// Minimal Markdown renderer for the legal copy. Port of RN
/// `modules/settings/legal/MarkdownText.tsx`: `#` / `##` headings, `>`
/// quotes, `-` bullets (one nested level by two-space indent), `---` rules and
/// inline **bold** / `code`. Consecutive plain lines stay separate lines
/// (dates, address blocks). Enough for the Terms and Privacy Policy without a
/// markdown package.
class MarkdownView extends StatelessWidget {
  const MarkdownView(this.markdown, {super.key});

  final String markdown;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final body = t.bodyMedium!.copyWith(color: c.textSecondary, height: 1.6);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final block in parseMarkdown(markdown))
          switch (block) {
            _Heading(level: 1, :final text) => Padding(
              padding: const EdgeInsets.only(bottom: ChummeSpace.s4),
              child: Semantics(
                header: true,
                child: Text(text, style: t.headlineSmall?.copyWith(color: c.textPrimary)),
              ),
            ),
            _Heading(:final text) => Padding(
              padding: const EdgeInsets.only(top: ChummeSpace.s6, bottom: ChummeSpace.s2),
              child: Semantics(
                header: true,
                child: Text(text, style: t.titleMedium?.copyWith(color: c.textPrimary)),
              ),
            ),
            _Quote(:final text) => Container(
              margin: const EdgeInsets.only(bottom: ChummeSpace.s3),
              padding: const EdgeInsets.fromLTRB(ChummeSpace.s3, ChummeSpace.s2, 0, ChummeSpace.s2),
              decoration: BoxDecoration(
                border: BorderDirectional(start: BorderSide(color: c.brandPrimary, width: 3)),
              ),
              child: Text.rich(_inline(text, body, c)),
            ),
            _Bullet(:final text, :final nested) => Padding(
              padding: EdgeInsetsDirectional.only(
                start: nested ? ChummeSpace.s6 : ChummeSpace.s1,
                bottom: ChummeSpace.s2,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: SizedBox(
                      width: 18,
                      child: Text(nested ? '◦' : '•', style: body.copyWith(color: c.pink300)),
                    ),
                  ),
                  Expanded(child: Text.rich(_inline(text, body, c))),
                ],
              ),
            ),
            _Rule() => Padding(
              padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s4),
              child: Divider(height: 1, color: c.hairlineLight),
            ),
            _Paragraph(:final lines) => Padding(
              padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
              child: Text.rich(_inline(lines.join('\n'), body, c)),
            ),
          },
      ],
    );
  }

  /// **bold** and `code` runs.
  static TextSpan _inline(String text, TextStyle base, ChummeThemeColors c) {
    final parts = RegExp(r'(\*\*[^*]+\*\*|`[^`]+`)');
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in parts.allMatches(text)) {
      if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start)));
      final run = m.group(0)!;
      spans.add(
        run.startsWith('**')
            ? TextSpan(
                text: run.substring(2, run.length - 2),
                style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600),
              )
            : TextSpan(
                text: run.substring(1, run.length - 1),
                style: TextStyle(fontFamily: 'monospace', color: c.textPrimary),
              ),
      );
      last = m.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return TextSpan(style: base, children: spans);
  }
}

sealed class MarkdownBlock {
  const MarkdownBlock();
}

class _Heading extends MarkdownBlock {
  const _Heading(this.level, this.text);
  final int level;
  final String text;
}

class _Quote extends MarkdownBlock {
  const _Quote(this.text);
  final String text;
}

class _Bullet extends MarkdownBlock {
  const _Bullet(this.text, {required this.nested});
  final String text;
  final bool nested;
}

class _Rule extends MarkdownBlock {
  const _Rule();
}

class _Paragraph extends MarkdownBlock {
  const _Paragraph(this.lines);
  final List<String> lines;
}

/// Same rules as RN `parse` in `MarkdownText.tsx`.
List<MarkdownBlock> parseMarkdown(String markdown) {
  final blocks = <MarkdownBlock>[];
  var para = <String>[];
  void flush() {
    if (para.isNotEmpty) blocks.add(_Paragraph(para));
    para = [];
  }

  for (final raw in markdown.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) {
      flush();
    } else if (line.startsWith('## ')) {
      flush();
      blocks.add(_Heading(2, line.substring(3)));
    } else if (line.startsWith('# ')) {
      flush();
      blocks.add(_Heading(1, line.substring(2)));
    } else if (line.startsWith('> ')) {
      flush();
      blocks.add(_Quote(line.substring(2)));
    } else if (line.startsWith('- ')) {
      flush();
      blocks.add(_Bullet(line.substring(2), nested: raw.startsWith('  ')));
    } else if (line == '---') {
      flush();
      blocks.add(const _Rule());
    } else {
      para.add(line);
    }
  }
  flush();
  return blocks;
}
