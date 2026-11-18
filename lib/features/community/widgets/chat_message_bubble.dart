import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/dates.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/link_preview.dart';
import '../data/room_message.dart';
import 'link_preview/message_body.dart';
import 'klipy_message_bubble.dart';
import 'message_reactions.dart';
import 'message_translation_view.dart';
import 'video_message_bubble.dart';
import 'voice_message_bubble.dart';

/// One message row. Port of RN `modules/community/components/ChatMessageBubble.tsx`;
/// the text and its link previews are `MessageBody`.
///
/// Added over RN: tapping the sender's photo or name opens their profile.
class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.isOwn,
    this.startsRun = true,
    this.onLongPress,
    this.onPressQuote,
    this.onOpenThread,
    this.onPressAuthor,
    this.highlighted = false,
    this.isPinned = false,
    this.currentUserId = '',
    this.onToggleReaction,
  });

  final RoomMessage message;
  final bool isOwn;

  /// First message of a run by this sender. Only it shows the photo and name,
  /// at the top of the row; later ones leave that space empty.
  final bool startsRun;

  /// Message options (the list's menu, or straight to reply in a thread).
  /// Never offered on a local message: there's nothing the server could do
  /// with its id yet.
  final ValueChanged<RoomMessage>? onLongPress;

  /// Tapping the quoted message, with its id.
  final ValueChanged<String>? onPressQuote;

  /// "N replies".
  final ValueChanged<RoomMessage>? onOpenThread;

  /// The sender's photo or name, on someone else's message.
  final ValueChanged<MessageAuthor>? onPressAuthor;

  /// Flashed after a jump to this message, so the eye finds it.
  final bool highlighted;
  final bool isPinned;

  /// Marks which reactions are yours.
  final String currentUserId;

  /// Tapping a reaction chip, with its emoji. Null shows the chips read-only.
  final void Function(RoomMessage message, String emoji)? onToggleReaction;

  static const _radius = Radius.circular(18);
  static const _tail = Radius.circular(4);
  static const _avatarSize = 28.0;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final author = message.author;
    final parent = message.parentMessage;
    final textColor = isOwn ? c.textOnBrand : c.textPrimary;
    final voiceNote = message.voiceNote;
    final videoNote = message.videoNote;
    final replies = message.replyCount;
    final meta = t.labelSmall?.copyWith(
      fontSize: ChummeType.caption,
      color: c.textMuted,
      fontWeight: FontWeight.w400,
    );
    final longPress = onLongPress == null || message.isLocal ? null : () => onLongPress!(message);
    final openAuthor = onPressAuthor == null || author == null
        ? null
        : () => onPressAuthor!(author);

    final attachment = message.attachment;
    // A message that is nothing but a video link is shown as the video, like
    // an uploaded one: no text bubble wrapped around the preview card.
    final linkOnly =
        attachment == null &&
        videoNote == null &&
        voiceNote == null &&
        findPreviewableLink(message.content) == message.content.trim();
    final Widget body = attachment != null
        ? KlipyMessageBubble(item: attachment, onLongPress: longPress)
        : videoNote != null
        ? VideoMessageBubble(messageId: message.id, note: videoNote, isOwn: isOwn)
        : voiceNote != null
        ? VoiceMessageBubble(messageId: message.id, note: voiceNote, isOwn: isOwn)
        : linkOnly
        ? MessageBody(
            messageId: message.id,
            content: message.content,
            isOwn: isOwn,
            style: t.bodyMedium?.copyWith(color: textColor),
            onLongPress: longPress,
          )
        : DecoratedBox(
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
              child: MessageBody(
                messageId: message.id,
                content: message.content,
                isOwn: isOwn,
                style: t.bodyMedium?.copyWith(color: textColor),
                onLongPress: longPress,
              ),
            ),
          );

    // Above the row, not in the bubble's column, so the photo lines up with the
    // first bubble rather than the name.
    final nameLabel = !isOwn && startsRun && author != null
        ? Semantics(
            button: openAuthor != null,
            hint: openAuthor != null ? 'Opens their profile' : null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: openAuthor,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: _avatarSize + ChummeSpace.s2 + ChummeSpace.s1,
                  bottom: 3,
                ),
                child: Text(
                  author.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.labelSmall?.copyWith(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ),
          )
        : null;

    final bubbleRow = Row(
      mainAxisAlignment: isOwn ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: ChummeSpace.s2,
      children: [
        if (!isOwn && startsRun)
          // Decorative for screen readers: the name above the bubble is the
          // labelled way to the profile.
          GestureDetector(
            excludeFromSemantics: true,
            onTap: openAuthor,
            child: ChummeAvatar(
              src: author?.avatarUrl,
              initials: ChummeAvatar.initialsOf(author?.name ?? author?.displayName ?? ''),
              size: _avatarSize,
            ),
          )
        else if (!isOwn)
          const SizedBox(width: _avatarSize),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
          child: Column(
            crossAxisAlignment: isOwn ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (parent != null)
                _Quote(
                  parent: parent,
                  onTap: onPressQuote == null ? null : () => onPressQuote!(parent.id),
                ),
              body,
              // Translated only on tap, into the language picked in the header.
              if (!isOwn &&
                  voiceNote == null &&
                  videoNote == null &&
                  attachment == null &&
                  !linkOnly)
                MessageTranslationView(message: message),
              MessageReactions(
                reactions: message.reactions,
                currentUserId: currentUserId,
                alignEnd: isOwn,
                onToggle: onToggleReaction == null || message.isLocal
                    ? null
                    : (emoji) => onToggleReaction!(message, emoji),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 3, left: ChummeSpace.s1, right: ChummeSpace.s1),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    if (isPinned)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 2,
                        children: [
                          Icon(PhosphorIconsFill.pushPin, size: 10, color: c.brandPrimary),
                          Text(
                            'Pinned',
                            style: meta?.copyWith(
                              color: c.brandPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    Text(formatClock(message.createdAt), style: meta),
                  ],
                ),
              ),
              if (replies > 0)
                Semantics(
                  button: true,
                  label: 'View $replies ${replies == 1 ? 'reply' : 'replies'}',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpenThread == null ? null : () => onOpenThread!(message),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: ChummeSpace.s1,
                        vertical: ChummeSpace.s1,
                      ),
                      child: Text(
                        '$replies ${replies == 1 ? 'reply' : 'replies'}',
                        style: meta?.copyWith(fontSize: ChummeType.caption, color: c.brandPrimary),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: 3),
      child: nameLabel == null
          ? bubbleRow
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [nameLabel, bubbleRow]),
    );

    return Semantics(
      onLongPress: longPress,
      onLongPressHint: 'Message options',
      child: GestureDetector(
        excludeFromSemantics: true,
        onLongPress: longPress,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : ChummeMotion.state,
          decoration: BoxDecoration(
            color: highlighted
                ? ChummePalette.pinkLegacy.withValues(alpha: 0.12)
                : ChummePalette.pinkLegacy.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(12),
          ),
          child: row,
        ),
      ),
    );
  }
}

/// The message this one replies to. Tapping it jumps there.
class _Quote extends StatelessWidget {
  const _Quote({required this.parent, this.onTap});

  final RoomMessage parent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final name = parent.author?.displayName;
    return Semantics(
      button: onTap != null,
      label: 'Replying to ${name ?? 'a message'}: ${parent.preview}',
      hint: onTap == null ? null : 'Go to quoted message',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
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
              if (name != null)
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.labelSmall?.copyWith(color: c.brandPrimary, letterSpacing: 0),
                ),
              Text(
                parent.preview,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.bodySmall?.copyWith(fontSize: ChummeType.bodySm, color: c.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
