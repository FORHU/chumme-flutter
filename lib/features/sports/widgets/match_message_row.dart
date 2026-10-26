import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../community/widgets/voice_message_bubble.dart';
import '../data/match_rows.dart';
import '../data/sport_message.dart';

/// One line of the match room. Port of RN `MatchMessageRow.tsx`.
///
/// A pair line holds the rival's next message on the left and your side's on
/// the right; a system line is the sports bot's commentary ("Kick off",
/// "GOAL — 1-0 34'"), centred across both columns like a spine.
class MatchMessageRow extends StatelessWidget {
  const MatchMessageRow({
    super.key,
    required this.row,
    required this.mySideId,
    required this.sideColors,
  });

  final MatchRow row;
  final String? mySideId;

  /// Resolved colour per team id. Decided for the pair, since one club's
  /// colour alone can't tell you whether it clashes with the other's.
  final Map<String, Color> sideColors;

  @override
  Widget build(BuildContext context) => switch (row) {
    MatchSystemRow(:final message) => _SystemLine(text: message.content ?? ''),
    MatchPairRow(:final left, :final right) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: 3),
      child: Row(
        // A short message sits at the top of the line, not stretched to meet
        // a taller one beside it.
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: ChummeSpace.s2,
        children: [
          // Both halves always drawn: they hold each column to its side.
          Expanded(child: left == null ? const SizedBox.shrink() : _cell(context, left, false)),
          Expanded(child: right == null ? const SizedBox.shrink() : _cell(context, right, true)),
        ],
      ),
    ),
  };

  Widget _cell(BuildContext context, SportMessage message, bool onRight) {
    final accent = sideColors[message.sportTeamId] ?? context.chumme.colors.brandPrimary;
    final note = message.voiceNote;
    return Column(
      crossAxisAlignment: onRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 2),
          child: Text(
            message.author?.displayName ?? 'Fan',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: ChummeType.caption,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        ),
        if (message.isVoice)
          VoiceMessageBubble(
            messageId: message.id,
            note: note!,
            isOwn: onRight && mySideId != null && message.sportTeamId == mySideId,
          )
        else
          _TextBubble(text: message.content ?? '', accent: accent),
      ],
    );
  }
}

/// A text message. The room only sends voice, but the server takes text too
/// and older rows have it. The club colour is a bar, not a fill: a club
/// colour behind body text fails contrast for half of any league.
class _TextBubble extends StatelessWidget {
  const _TextBubble({required this.text, required this.accent});

  final String text;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: ChummePalette.grey910,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: ChummeType.body, height: 19 / 14, color: c.textPrimary),
      ),
    );
  }
}

class _SystemLine extends StatelessWidget {
  const _SystemLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s6, vertical: ChummeSpace.s2),
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ChummePalette.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: 5),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: ChummeType.caption,
                fontWeight: FontWeight.w600,
                color: c.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
