import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../data/room_message.dart';
import '../providers/pinned_messages.dart';

enum MessageAction { reply, pin, unpin, viewProfile, report }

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
}) {
  return showModalBottomSheet<MessageAction>(
    context: context,
    showDragHandle: true,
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
      return SafeArea(
        child: Column(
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
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

/// A stray tap on the banner's close button would take an announcement away
/// from the whole Circle, so it asks first.
Future<bool> confirmUnpin(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Unpin message?'),
      content: const Text(
        'It will be removed from the pinned messages for everyone in this Circle.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Unpin')),
      ],
    ),
  );
  return ok ?? false;
}

Future<void> showPinLimitReached(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Pin limit reached'),
    content: const Text(
      'A Circle can have up to $maxPinnedMessages pinned messages. Unpin one to pin this.',
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
  ),
);
