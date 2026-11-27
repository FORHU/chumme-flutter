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

/// One message, shown as a post: a card across the chat with who sent it and
/// when, what they wrote or sent, then its reactions and replies. Every
/// message reads the same whoever sent it, like a feed, rather than as chat
/// bubbles split left and right. Started as a port of RN
/// `modules/community/components/ChatMessageBubble.tsx`; the text and its
/// link previews are `MessageBody`.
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
    this.onRemoveFailed,
  });

  final RoomMessage message;
  final bool isOwn;

  /// First message of a run by this sender. Each post carries its own header,
  /// so this only tightens the gap to the post before it.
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

  /// "Remove" on a message the server refused, with its id. Null hides it.
  final ValueChanged<String>? onRemoveFailed;

  static const _avatarSize = 36.0;

  /// Text placed in a video message's content when it has no caption.
  static const _videoPlaceholder = 'video message';

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final author = message.author;
    final parent = message.parentMessage;
    final voiceNote = message.voiceNote;
    final videoNote = message.videoNote;
    final attachment = message.attachment;
    final replies = message.replyCount;
    final meta = t.labelSmall?.copyWith(
      fontSize: ChummeType.caption,
      color: c.textMuted,
      fontWeight: FontWeight.w400,
    );
    final longPress = onLongPress == null || message.isLocal ? null : () => onLongPress!(message);
    // Your own name isn't a way to your profile from here.
    final openAuthor = isOwn || onPressAuthor == null || author == null
        ? null
        : () => onPressAuthor!(author);

    // A message that is nothing but a video link is shown as the video, like
    // an uploaded one: no text wrapped around the preview card.
    final linkOnly =
        attachment == null &&
        videoNote == null &&
        voiceNote == null &&
        findPreviewableLink(message.content) == message.content.trim();
    final isText = attachment == null && videoNote == null && voiceNote == null;

    final textStyle = t.bodyMedium?.copyWith(color: c.textPrimary);
    Widget textBody() => MessageBody(
      messageId: message.id,
      content: message.content,
      isOwn: false,
      style: textStyle,
      onLongPress: longPress,
    );

    // What was sent, between the header and the footer. The video runs edge
    // to edge; everything else sits inside the card's padding.
    final caption = message.content.trim();
    final hasVideoCaption =
        videoNote != null && caption.isNotEmpty && caption.toLowerCase() != _videoPlaceholder;
    final List<Widget> content = [
      if (hasVideoCaption) _inset(textBody()),
      if (videoNote != null)
        Padding(
          padding: const EdgeInsets.only(top: ChummeSpace.s3),
          child: VideoMessageBubble(
            messageId: message.id,
            note: videoNote,
            isOwn: isOwn,
            fullWidth: true,
          ),
        )
      else if (attachment != null)
        _inset(
          Align(
            alignment: Alignment.centerLeft,
            child: KlipyMessageBubble(item: attachment, onLongPress: longPress),
          ),
        )
      else if (voiceNote != null)
        _inset(
          Align(
            alignment: Alignment.centerLeft,
            child: VoiceMessageBubble(messageId: message.id, note: voiceNote, isOwn: isOwn),
          ),
        )
      else
        _inset(textBody()),
      // Translated only on tap, into the language picked in the header.
      if (!isOwn && isText && !linkOnly)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
          child: MessageTranslationView(message: message),
        ),
      if (message.sendError case final reason?)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            ChummeSpace.s3,
            ChummeSpace.s2,
            ChummeSpace.s2,
            0,
          ),
          child: _NotSent(
            reason: reason,
            onRemove: onRemoveFailed == null ? null : () => onRemoveFailed!(message.id),
          ),
        ),
    ];

    final pinnedLabel = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        Icon(PhosphorIconsFill.pushPin, size: 10, color: c.brandPrimary),
        Text(
          'Pinned',
          style: meta?.copyWith(color: c.brandPrimary, fontWeight: FontWeight.w600),
        ),
      ],
    );

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s3, ChummeSpace.s3, ChummeSpace.s3, 0),
      child: Row(
        spacing: ChummeSpace.s2,
        children: [
          // Decorative for screen readers: the name beside it is the labelled
          // way to the profile.
          GestureDetector(
            excludeFromSemantics: true,
            onTap: openAuthor,
            child: ChummeAvatar(
              src: author?.avatarUrl,
              initials: ChummeAvatar.initialsOf(author?.name ?? author?.displayName ?? ''),
              size: _avatarSize,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 1,
              children: [
                Semantics(
                  button: openAuthor != null,
                  hint: openAuthor != null ? 'Opens their profile' : null,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: openAuthor,
                    child: Text(
                      isOwn ? 'You' : (author?.displayName ?? 'Someone'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall?.copyWith(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                Row(
                  spacing: 6,
                  children: [
                    Text(formatClock(message.createdAt), style: meta),
                    if (isPinned) pinnedLabel,
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final repliesLink = replies > 0
        ? Semantics(
            button: true,
            label: 'View $replies ${replies == 1 ? 'reply' : 'replies'}',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onOpenThread == null ? null : () => onOpenThread!(message),
              child: Padding(
                padding: const EdgeInsets.all(ChummeSpace.s1),
                child: Text(
                  '$replies ${replies == 1 ? 'reply' : 'replies'}',
                  style: meta?.copyWith(fontSize: ChummeType.caption, color: c.brandPrimary),
                ),
              ),
            ),
          )
        : null;

    final footer = message.reactions.isNotEmpty || repliesLink != null
        ? Padding(
            padding: const EdgeInsets.fromLTRB(
              ChummeSpace.s2,
              ChummeSpace.s1,
              ChummeSpace.s2,
              ChummeSpace.s2,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: MessageReactions(
                      reactions: message.reactions,
                      currentUserId: currentUserId,
                      alignEnd: false,
                      onToggle: onToggleReaction == null || message.isLocal
                          ? null
                          : (emoji) => onToggleReaction!(message, emoji),
                    ),
                  ),
                ),
                ?repliesLink,
              ],
            ),
          )
        // A video ends flush with the card; anything else needs room below.
        : SizedBox(
            height: videoNote != null && message.sendError == null ? 0 : ChummeSpace.s3,
          );

    final card = Container(
      margin: EdgeInsets.fromLTRB(
        ChummeSpace.s3,
        startsRun ? ChummeSpace.s2 : ChummeSpace.s1,
        ChummeSpace.s3,
        ChummeSpace.s1,
      ),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surfaceCard,
        borderRadius: BorderRadius.circular(ChummeRadius.md),
        border: Border.all(
          color: isOwn ? c.brandPrimary.withValues(alpha: 0.4) : c.hairlineFaint,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          if (parent != null)
            _inset(
              _Quote(
                parent: parent,
                onTap: onPressQuote == null ? null : () => onPressQuote!(parent.id),
              ),
            ),
          ...content,
          footer,
        ],
      ),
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
          child: card,
        ),
      ),
    );
  }

  /// Inside the card's side padding, a little below what comes before.
  static Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.fromLTRB(ChummeSpace.s3, ChummeSpace.s2, ChummeSpace.s3, 0),
    child: child,
  );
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

/// Under a message the server refused: why, and a way to clear it away.
class _NotSent extends StatelessWidget {
  const _NotSent({required this.reason, this.onRemove});

  final String reason;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final error = Theme.of(context).colorScheme.error;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      spacing: ChummeSpace.s1,
      children: [
        Icon(PhosphorIconsRegular.warningCircle, size: 16, color: error),
        Expanded(
          child: Text(
            'Not sent. $reason',
            style: t.bodySmall?.copyWith(fontSize: ChummeType.caption, color: error),
          ),
        ),
        if (onRemove != null)
          TextButton(
            onPressed: onRemove,
            style: TextButton.styleFrom(
              foregroundColor: error,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s2),
            ),
            child: const Text('Remove'),
          ),
      ],
    );
  }
}
