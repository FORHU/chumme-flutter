import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/room_message.dart';
import 'reaction_emoji.dart';

/// The emoji chips under a message: each emoji with how many left it. Yours
/// are outlined in the brand colour, and tapping a chip adds or removes yours.
class MessageReactions extends StatelessWidget {
  const MessageReactions({
    super.key,
    required this.reactions,
    required this.currentUserId,
    required this.alignEnd,
    this.onToggle,
  });

  final List<MessageReaction> reactions;
  final String currentUserId;

  /// Under your own message the chips line up on the right, like the bubble.
  final bool alignEnd;

  /// Null leaves the chips read-only.
  final ValueChanged<String>? onToggle;

  @override
  Widget build(BuildContext context) {
    if (reactions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: ChummeSpace.s1),
      child: Wrap(
        alignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
        spacing: ChummeSpace.s1,
        runSpacing: ChummeSpace.s1,
        children: [
          for (final r in reactions)
            _ReactionChip(
              reaction: r,
              mine: r.by(currentUserId),
              onTap: onToggle == null ? null : () => onToggle!(r.emoji),
            ),
        ],
      ),
    );
  }
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({required this.reaction, required this.mine, this.onTap});

  final MessageReaction reaction;
  final bool mine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final count = reaction.count;
    final people = count == 1 ? '1 person' : '$count people';
    return Semantics(
      button: onTap != null,
      selected: mine,
      label: '${reaction.emoji} $people${mine ? ', including you' : ''}',
      hint: onTap == null ? null : (mine ? 'Removes your reaction' : 'Adds your reaction'),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : ChummeMotion.state,
          constraints: const BoxConstraints(minHeight: 28),
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s2, vertical: 3),
          decoration: BoxDecoration(
            color: mine ? c.brandPrimary.withValues(alpha: 0.16) : c.surfaceCardHover,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: mine ? c.brandPrimary : c.textPrimary.withValues(alpha: 0.08),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              ReactionEmoji(reaction.emoji, size: ChummeType.body + 3),
              Text(
                '$count',
                style: t.labelSmall?.copyWith(
                  fontSize: ChummeType.caption,
                  fontWeight: FontWeight.w600,
                  color: mine ? c.brandPrimary : c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
