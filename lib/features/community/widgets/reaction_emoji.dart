import 'package:animated_emoji/animated_emoji.dart';
import 'package:flutter/material.dart';

/// An emoji that plays its Noto animation once when it appears, then rests on
/// the last frame, like Telegram's reactions. Tapping it plays it again.
///
/// Emojis without an animation (about half of all emojis) show as the phone's
/// own glyph, as does any emoji whose animation can't load. With reduced
/// motion on, it never animates.
class ReactionEmoji extends StatefulWidget {
  const ReactionEmoji(this.emoji, {super.key, required this.size, this.replayOnTap = false});

  final String emoji;
  final double size;

  /// Plays the animation again on tap. Leave off where a tap already does
  /// something else (a chip toggles your reaction).
  final bool replayOnTap;

  /// The animated version of [emoji], or null. Keyboards disagree about the
  /// VS-16 selector (❤️ vs ❤) and so do the animation ids, so this tries the
  /// emoji as given, without it, and with it.
  static AnimatedEmojiData? animationFor(String emoji) {
    final bare = emoji.replaceAll('️', '');
    return AnimatedEmojis.fromEmojiString(emoji) ??
        AnimatedEmojis.fromEmojiString(bare) ??
        AnimatedEmojis.fromEmojiString('$bare️');
  }

  @override
  State<ReactionEmoji> createState() => _ReactionEmojiState();
}

class _ReactionEmojiState extends State<ReactionEmoji> {
  /// Bumped to remount the animation, which replays it from the start.
  int _play = 0;

  @override
  Widget build(BuildContext context) {
    final glyph = Text(
      widget.emoji,
      style: TextStyle(fontSize: widget.size * 0.86, height: 1),
      textAlign: TextAlign.center,
    );
    final data = ReactionEmoji.animationFor(widget.emoji);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (data == null) {
      return SizedBox.square(
        dimension: widget.size,
        child: Center(child: glyph),
      );
    }

    final animated = AnimatedEmoji(
      data,
      key: ValueKey(_play),
      size: widget.size,
      repeat: false,
      animate: !reduceMotion,
      errorWidget: Center(child: glyph),
    );
    if (!widget.replayOnTap || reduceMotion) return animated;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _play++),
      child: animated,
    );
  }
}
