import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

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
    final c = context.chumme.colors;
    final accent = sideColors[message.sportTeamId] ?? c.brandPrimary;
    final note = message.voiceNote;
    return Column(
      crossAxisAlignment: onRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Flexible(
                child: Text(
                  message.author?.displayName ?? 'Fan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: ChummeType.caption,
                    fontWeight: FontWeight.w700,
                    // A dark club colour alone would vanish on this ground.
                    color: Color.lerp(accent, c.textPrimary, 0.4),
                  ),
                ),
              ),
              Text(
                _ago(message.createdAt),
                maxLines: 1,
                style: TextStyle(fontSize: ChummeType.caption, color: c.textMuted),
              ),
            ],
          ),
        ),
        if (message.isVoice)
          VoiceMessageBubble(
            messageId: message.id,
            note: note!,
            isOwn: onRight && mySideId != null && message.sportTeamId == mySideId,
            accent: accent,
            dense: true,
            tailRight: onRight,
          )
        else
          _TextBubble(text: message.content ?? '', accent: accent),
      ],
    );
  }

  /// "now", "4m", "2h": enough to tell a fresh shout from an old one.
  static String _ago(DateTime at) {
    final d = DateTime.now().difference(at);
    if (d.inMinutes < 1) return 'now';
    if (d.inHours < 1) return '${d.inMinutes}m';
    return '${d.inHours}h';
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
        color: Theme.brightnessOf(context) == Brightness.light
            ? c.surfaceCardHover
            : ChummePalette.grey910,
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

/// The bot's commentary, as a marker on the timeline between the columns: a
/// hairline either side of a pill. A goal gets gold and a ball.
class _SystemLine extends StatelessWidget {
  const _SystemLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final goal = text.toUpperCase().contains('GOAL');
    final tone = goal ? c.biasGold : c.textMuted;
    final rule = Expanded(child: Container(height: 1, color: c.hairlineLight));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: ChummeSpace.s3),
      child: Row(
        spacing: ChummeSpace.s2,
        children: [
          rule,
          Flexible(
            flex: 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tone.withValues(alpha: goal ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(ChummeRadius.pill),
                border: goal ? Border.all(color: tone.withValues(alpha: 0.4)) : null,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    if (goal) Icon(PhosphorIconsFill.soccerBall, size: 13, color: tone),
                    Flexible(
                      child: Text(
                        text,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: ChummeType.caption,
                          fontWeight: FontWeight.w700,
                          color: goal ? tone : c.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          rule,
        ],
      ),
    );
  }
}
