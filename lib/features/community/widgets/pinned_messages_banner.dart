import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/room_message.dart';

/// The room's pinned announcements, one at a time, at the top of the room.
/// Port of RN `PinnedMessagesBanner.tsx`. Every member sees it; only a
/// Community Admin gets the unpin button.
///
/// Tapping jumps to the message shown, then moves on to the next pin, so
/// repeated taps walk them all. The segments on the left say how many there
/// are and which is shown, where the eye already is.
class PinnedMessagesBanner extends StatefulWidget {
  const PinnedMessagesBanner({
    super.key,
    required this.pinned,
    required this.currentUserId,
    required this.onJump,
    this.onUnpin,
  });

  /// Newest first.
  final List<RoomMessage> pinned;
  final String currentUserId;
  final ValueChanged<RoomMessage> onJump;

  /// Null hides the unpin button.
  final ValueChanged<RoomMessage>? onUnpin;

  @override
  State<PinnedMessagesBanner> createState() => _PinnedMessagesBannerState();
}

class _PinnedMessagesBannerState extends State<PinnedMessagesBanner> {
  String? _activeId;

  @override
  void initState() {
    super.initState();
    _activeId = widget.pinned.firstOrNull?.id;
  }

  @override
  void didUpdateWidget(PinnedMessagesBanner old) {
    super.didUpdateWidget(old);
    // A new pin goes to the front: show it, since whoever pinned it will be
    // looking for it.
    final newest = widget.pinned.firstOrNull?.id;
    if (newest != old.pinned.firstOrNull?.id) _activeId = newest;
  }

  String _sender(RoomMessage m) {
    final author = m.author;
    if (author != null) return author.displayName;
    return m.isFrom(widget.currentUserId) ? 'You' : 'User';
  }

  @override
  Widget build(BuildContext context) {
    final pinned = widget.pinned;
    if (pinned.isEmpty) return const SizedBox.shrink();

    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    // Fall back to the first pin if the one shown was just unpinned.
    final found = pinned.indexWhere((p) => p.id == _activeId);
    final index = found == -1 ? 0 : found;
    final message = pinned[index];
    final count = pinned.length;
    final sender = _sender(message);
    final onUnpin = widget.onUnpin;

    void onTap() {
      widget.onJump(message);
      if (count > 1) setState(() => _activeId = pinned[(index + 1) % count].id);
    }

    return Material(
      color: Theme.brightnessOf(context) == Brightness.light
          ? c.surfaceCard
          : ChummePalette.maroon925,
      shape: Border(bottom: BorderSide(color: c.textPrimary.withValues(alpha: 0.06))),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: 'Pinned message ${index + 1} of $count from $sender: ${message.preview}',
                hint: count > 1
                    ? 'Jumps to this message and shows the next pin'
                    : 'Jumps to this message',
                excludeSemantics: true,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      ChummeSpace.s4,
                      ChummeSpace.s2,
                      0,
                      ChummeSpace.s2,
                    ),
                    child: Row(
                      spacing: 10,
                      children: [
                        SizedBox(
                          width: 3,
                          height: 36,
                          child: Column(
                            spacing: 2,
                            children: [
                              for (var i = 0; i < count; i++)
                                Expanded(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: i == index
                                          ? c.brandPrimary
                                          : ChummePalette.pinkLegacy.withValues(alpha: 0.3),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                count > 1
                                    ? 'Pinned message ${index + 1} of $count'
                                    : 'Pinned message',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.labelSmall?.copyWith(
                                  fontSize: ChummeType.bodySm,
                                  letterSpacing: 0,
                                  color: c.brandPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '$sender: ',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: c.textPrimary,
                                      ),
                                    ),
                                    TextSpan(text: message.preview),
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.bodySmall?.copyWith(
                                  fontSize: ChummeType.bodySm,
                                  color: c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (onUnpin != null)
              Padding(
                padding: const EdgeInsets.only(right: ChummeSpace.s1),
                child: IconButton(
                  tooltip: 'Unpin message',
                  onPressed: () => onUnpin(message),
                  color: c.textMuted,
                  icon: const Icon(PhosphorIconsBold.x, size: 18),
                ),
              )
            else
              const SizedBox(width: ChummeSpace.s4),
          ],
        ),
      ),
    );
  }
}
