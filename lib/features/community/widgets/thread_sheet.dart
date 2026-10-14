import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/api_exception.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/room_message.dart';
import '../providers/thread_replies_provider.dart';
import 'chat_message_bubble.dart';

/// A message's replies, in a sheet over the room. Port of RN `ThreadModal.tsx`.
///
/// Replies aren't in the room's list: the API returns top-level messages only,
/// so "N replies" is the only sign they exist, and opening them takes a second
/// request scoped to the parent.
///
/// Long-pressing any message here replies to it: the sheet closes and the
/// composer picks up the reply, since the sheet would cover it.
Future<void> showThreadSheet(
  BuildContext context, {
  required String roomId,
  required RoomMessage parent,
  required String currentUserId,
  required ValueChanged<RoomMessage> onReply,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.78),
    builder: (context) => _ThreadSheet(
      roomId: roomId,
      parent: parent,
      currentUserId: currentUserId,
      onReply: (message) {
        Navigator.pop(context);
        onReply(message);
      },
    ),
  );
}

class _ThreadSheet extends ConsumerWidget {
  const _ThreadSheet({
    required this.roomId,
    required this.parent,
    required this.currentUserId,
    required this.onReply,
  });

  final String roomId;
  final RoomMessage parent;
  final String currentUserId;
  final ValueChanged<RoomMessage> onReply;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final provider = threadRepliesProvider((roomId: roomId, parentId: parent.id));
    final replies = ref.watch(provider);
    final count = replies.value?.length ?? parent.replyCount;

    Widget centered(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: ChummeSpace.s4),
      child: Center(child: child),
    );

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: ChummeSpace.s4, right: ChummeSpace.s1),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('$count ${count == 1 ? 'reply' : 'replies'}', style: t.titleSmall),
                  ),
                ),
                IconButton(
                  tooltip: 'Close thread',
                  onPressed: () => Navigator.pop(context),
                  color: ChummePalette.mauve400,
                  icon: const Icon(PhosphorIconsBold.x, size: 20),
                ),
              ],
            ),
          ),
          ChatMessageBubble(
            message: parent,
            isOwn: parent.isFrom(currentUserId),
            onLongPress: onReply,
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(ChummeSpace.s4, ChummeSpace.s2, ChummeSpace.s4, 0),
            child: Divider(height: 1, thickness: 0.5, color: ChummePalette.mauve800),
          ),
          Flexible(
            child: switch (replies) {
              AsyncData(value: final items) when items.isEmpty => centered(
                Text('No replies yet', style: t.bodySmall?.copyWith(color: ChummePalette.mauve400)),
              ),
              AsyncData(value: final items) => ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(top: ChummeSpace.s2, bottom: ChummeSpace.s3),
                itemCount: items.length,
                itemBuilder: (context, i) => ChatMessageBubble(
                  key: ValueKey(items[i].id),
                  message: items[i],
                  isOwn: items[i].isFrom(currentUserId),
                  onLongPress: onReply,
                ),
              ),
              AsyncError(:final error) => centered(
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      error is ApiException ? error.message : 'Couldn’t load replies',
                      textAlign: TextAlign.center,
                      style: t.bodySmall?.copyWith(color: ChummePalette.mauve400),
                    ),
                    TextButton(
                      onPressed: () => ref.invalidate(provider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              _ => centered(CircularProgressIndicator(color: c.brandPrimary)),
            },
          ),
        ],
      ),
    );
  }
}
