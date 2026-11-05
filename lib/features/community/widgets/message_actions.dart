import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/dialogs.dart';
import '../../../ds/sheets.dart';
import '../data/room_message.dart';
import '../providers/pinned_messages.dart';

enum MessageAction { reply, pin, unpin, viewProfile, report, delete }

/// The long-press menu on a message (RN `handleLongPress` in
/// `ChatMessageList.tsx`). Someone else's message also offers their profile
/// (not in RN) and Report, which is set apart in the error colour.
Future<MessageAction?> showMessageActions(
  BuildContext context, {
  required RoomMessage message,
  required bool canPin,
  required bool isPinned,
  bool canViewProfile = false,
  bool canReport = false,
  bool canDelete = false,
}) {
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
