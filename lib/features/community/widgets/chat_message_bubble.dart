import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/room_message.dart';

/// One message row. Port of RN `modules/community/components/ChatMessageBubble.tsx`
/// without the parts that are separate tasks: long-press menu (reply, pin,
/// report), translation, link previews, voice playback, thread replies.
class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({super.key, required this.message, required this.isOwn});

  final RoomMessage message;
  final bool isOwn;

  static const _radius = Radius.circular(18);
  static const _tail = Radius.circular(4);

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final author = message.author;
    final parent = message.parentMessage;
    final textColor = isOwn ? c.textOnBrand : c.textPrimary;

    final bubble = DecoratedBox(
      decoration: BoxDecoration(
        color: isOwn ? c.brandPrimary : c.surfaceCardHover,
        borderRadius: BorderRadius.only(
          topLeft: _radius,
          topRight: _radius,
          bottomLeft: isOwn ? _radius : _tail,
          bottomRight: isOwn ? _tail : _radius,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: message.voiceNote != null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                spacing: ChummeSpace.s2,
                children: [
                  Icon(PhosphorIconsFill.microphone, size: 16, color: textColor),
                  Text('Voice message', style: t.bodyMedium?.copyWith(color: textColor)),
                ],
              )
            : Text(message.content, style: t.bodyMedium?.copyWith(color: textColor)),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: 3),
      child: Row(
        mainAxisAlignment: isOwn ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: ChummeSpace.s2,
        children: [
          if (!isOwn)
            // Decorative: the name is printed above the bubble.
            ChummeAvatar(
              src: author?.avatarUrl,
              initials: ChummeAvatar.initialsOf(author?.name ?? author?.displayName ?? ''),
              size: 28,
            ),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
            child: Column(
              crossAxisAlignment: isOwn ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (!isOwn && author != null)
                  Padding(
                    padding: const EdgeInsets.only(left: ChummeSpace.s1, bottom: 3),
                    child: Text(
                      author.displayName,
                      style: t.labelSmall?.copyWith(
                        color: c.textSecondary,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                if (parent != null) _Quote(parent: parent),
                bubble,
                Padding(
                  padding: const EdgeInsets.only(
                    top: 3,
                    left: ChummeSpace.s1,
                    right: ChummeSpace.s1,
                  ),
                  child: Text(
                    _time(message.createdAt),
                    style: t.labelSmall?.copyWith(
                      fontSize: 10,
                      color: c.textMuted,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 24-hour `HH:mm`, as RN.
  static String _time(DateTime at) =>
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
}

/// The message this one replies to.
class _Quote extends StatelessWidget {
  const _Quote({required this.parent});

  final RoomMessage parent;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(ChummeSpace.s2),
      decoration: BoxDecoration(
        color: c.textPrimary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: c.brandPrimary, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (parent.author != null)
            Text(
              parent.author!.displayName,
              style: t.labelSmall?.copyWith(color: c.brandPrimary, letterSpacing: 0),
            ),
          Text(
            parent.preview,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.bodySmall?.copyWith(fontSize: 12, color: c.textMuted),
          ),
        ],
      ),
    );
  }
}
