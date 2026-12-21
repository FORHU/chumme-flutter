import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../data/link_preview.dart';
import 'embed_web_view.dart';
import 'link_preview_card.dart';
import 'video_card_frame.dart';

/// Chat message text with tappable links, plus a preview card for the first
/// link that gets one. Port of RN `MessageBody.tsx`; the bubble chrome stays
/// in `ChatMessageBubble`.
class MessageBody extends StatefulWidget {
  const MessageBody({
    super.key,
    required this.messageId,
    required this.content,
    required this.isOwn,
    required this.style,
    this.onLongPress,
    this.textPadding = EdgeInsets.zero,
    this.maxMediaHeight,
  });

  final String messageId;
  final String content;
  final bool isOwn;
  final TextStyle? style;

  /// The bubble's long press, forwarded to the card's own tap targets.
  final VoidCallback? onLongPress;

  /// Around the words only, so a preview card may run wider than they do.
  final EdgeInsets textPadding;

  /// Caps a tall video in the preview card.
  final double? maxMediaHeight;

  @override
  State<MessageBody> createState() => _MessageBodyState();
}

class _MessageBodyState extends State<MessageBody> {
  late List<MessageSegment> _segments;
  String? _previewUrl;
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(MessageBody old) {
    super.didUpdateWidget(old);
    if (old.content != widget.content) _parse();
  }

  void _parse() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    _segments = splitMessageByLinks(widget.content);
    _previewUrl = findPreviewableLink(widget.content);
  }

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final previewUrl = _previewUrl;
    // A message that's nothing but the link it previews doesn't need the raw
    // URL repeated under the card.
    final showText = previewUrl == null || widget.content.trim() != previewUrl;
    final hasLinks = _segments.any((s) => s is LinkSegment);

    final Widget? text = !showText
        ? null
        : Padding(
            padding: widget.textPadding,
            child: !hasLinks
                ? Text(widget.content, style: widget.style)
                : Text.rich(TextSpan(style: widget.style, children: _spans())),
          );

    if (previewUrl == null) return text!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Centred in the card; the text below stays left-aligned.
        Center(
          child: LinkPreviewCard(
            target: PreviewTarget(
              url: previewUrl,
              messageId: widget.messageId,
              isOwn: widget.isOwn,
              hasTextBelow: showText,
              onLongPress: widget.onLongPress,
              maxMediaHeight: widget.maxMediaHeight,
            ),
          ),
        ),
        ?text,
      ],
    );
  }

  List<InlineSpan> _spans() {
    // Recognizers are rebuilt with the spans; the old ones are disposed first.
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    // On the own (brand pink) bubble a link is underlined white rather than a
    // second pink.
    final linkColor = widget.isOwn ? ChummePalette.white : context.chumme.colors.pink300;
    final linkStyle = TextStyle(
      color: linkColor,
      decoration: TextDecoration.underline,
      decorationColor: linkColor,
    );
    final spans = <InlineSpan>[];
    for (final segment in _segments) {
      if (segment is LinkSegment) {
        final recognizer = TapGestureRecognizer()..onTap = () => openExternally(segment.value);
        _recognizers.add(recognizer);
        spans.add(TextSpan(text: segment.value, style: linkStyle, recognizer: recognizer));
      } else {
        spans.add(TextSpan(text: segment.value));
      }
    }
    return spans;
  }
}
