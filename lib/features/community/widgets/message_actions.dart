import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/dialogs.dart';
import '../../../ds/sheets.dart';
import '../../../ds/tokens.dart';
import '../data/chat_limits.dart';
import '../data/room_message.dart';
import '../providers/pinned_messages.dart';
import 'emoji_reaction_picker.dart';
import 'reaction_emoji.dart';

enum MessageAction { reply, pin, unpin, viewProfile, report, delete }

/// The long-press menu on a message (RN `handleLongPress` in
/// `ChatMessageList.tsx`). Someone else's message also offers their profile
/// (not in RN) and Report, which is set apart in the error colour.
///
/// With [onReact], a row of quick reactions sits on top; picking one closes
/// the menu (returning null) and calls [onReact]. The ones [myReactions]
/// already holds show as selected, and picking one takes it off.
Future<MessageAction?> showMessageActions(
  BuildContext context, {
  required RoomMessage message,
  required bool canPin,
  required bool isPinned,
  bool canViewProfile = false,
  bool canReport = false,
  bool canDelete = false,
  ValueChanged<String>? onReact,
  Set<String> myReactions = const {},
}) {
  // The sheet's own context is gone once it closes; the picker opens from this.
  final outer = context;
  return showChummeSheet<MessageAction>(
    context,
    builder: (context) {
      final c = context.chumme.colors;
      final t = Theme.of(context).textTheme;
      final error = Theme.of(context).colorScheme.error;
      Widget item(MessageAction action, IconData icon, String label, {bool destructive = false}) =>
          ListTile(
            leading: Icon(icon, color: destructive ? error : c.textSecondary),
            title: Text(label, style: t.bodyLarge?.copyWith(color: destructive ? error : null)),
            onTap: () => Navigator.pop(context, action),
          );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              message.preview,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.bodySmall?.copyWith(color: c.textMuted),
            ),
          ),
          if (onReact != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  // Flexible: seven 44px targets don't fit the narrowest phones.
                  for (final emoji in quickReactions)
                    Flexible(
                      child: _QuickReaction(
                        emoji: emoji,
                        selected: myReactions.contains(emoji),
                        onTap: () {
                          Navigator.pop(context);
                          onReact(emoji);
                        },
                      ),
                    ),
                  Flexible(
                    child: MoreReactionsButton(
                      onTap: () async {
                        Navigator.pop(context);
                        if (!outer.mounted) return;
                        final emoji = await showEmojiReactionPicker(outer);
                        if (emoji != null) onReact(emoji);
                      },
                    ),
                  ),
                ],
              ),
            ),
          item(MessageAction.reply, PhosphorIconsRegular.arrowBendUpLeft, 'Reply'),
          if (canPin)
            isPinned
                ? item(MessageAction.unpin, PhosphorIconsRegular.pushPinSlash, 'Unpin')
                : item(MessageAction.pin, PhosphorIconsRegular.pushPin, 'Pin'),
          if (canViewProfile)
            item(MessageAction.viewProfile, PhosphorIconsRegular.userCircle, 'View profile'),
          if (canReport)
            item(MessageAction.report, PhosphorIconsRegular.flag, 'Report', destructive: true),
          if (canDelete)
            item(MessageAction.delete, PhosphorIconsRegular.trash, 'Delete', destructive: true),
          const SizedBox(height: 8),
        ],
      );
    },
  );
}

/// Deleting is permanent. The server has no message-deleted event, so other
/// members keep seeing it until their next history load.
Future<bool> confirmDeleteMessage(BuildContext context) => showChummeConfirm(
  context,
  title: 'Delete message?',
  message: 'This will remove it for everyone. This action cannot be undone.',
  confirmLabel: 'Delete',
  destructive: true,
);

class _QuickReaction extends StatelessWidget {
  const _QuickReaction({required this.emoji, required this.selected, required this.onTap});

  final String emoji;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: selected ? 'Remove $emoji reaction' : 'React with $emoji',
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.brandPrimary.withValues(alpha: selected ? 0.18 : 0),
            border: Border.all(
              color: c.brandPrimary.withValues(alpha: selected ? 1 : 0),
              width: 1.5,
            ),
          ),
          child: ReactionEmoji(emoji, size: ChummeType.displayMd),
        ),
      ),
    );
  }
}

/// Deleting is permanent. The server has no message-deleted event, so other
/// members keep seeing it until their next history load.
Future<bool> confirmDeleteMessage(BuildContext context) => showChummeConfirm(
  context,
  title: 'Delete message?',
  message: 'This will remove it for everyone. This action cannot be undone.',
  confirmLabel: 'Delete',
  destructive: true,
);

/// A stray tap on the banner's close button would take an announcement away
/// from the whole Circle, so it asks first.
Future<bool> confirmUnpin(BuildContext context) => showChummeConfirm(
  context,
  title: 'Unpin message?',
  message: 'It will be removed from the pinned messages for everyone in this Circle.',
  confirmLabel: 'Unpin',
);

Future<void> showPinLimitReached(BuildContext context) => showChummeNotice(
  context,
  title: 'Pin limit reached',
  message: 'A Circle can have up to $maxPinnedMessages pinned messages. Unpin one to pin this.',
);
