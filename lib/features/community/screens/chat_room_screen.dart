import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/auth/auth_session.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../providers/chat_room_controller.dart';
import '../widgets/chat_input.dart';
import '../widgets/chat_message_list.dart';
import '../widgets/community_state_view.dart';

/// A Circle chat room: history, live messages, and the text composer.
/// Port of RN `app/(tabs)/community/chat-room.tsx`.
///
/// Not ported yet: leave circle, translation language, the YouTube live
/// player, replies and threads, pinned messages, and voice messages.
class ChatRoomScreen extends ConsumerWidget {
  const ChatRoomScreen({super.key, required this.roomId, required this.roomName});

  final String roomId;
  final String roomName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final title = roomName.isEmpty ? 'Chat' : roomName;

    if (roomId.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const CommunityStateView(
          icon: PhosphorIconsRegular.warningCircle,
          title: 'Room not found',
        ),
      );
    }

    final provider = chatRoomControllerProvider((roomId: roomId, roomName: roomName));
    final room = ref.watch(provider);
    final me = ref.watch(currentUserProvider)?.id ?? '';
    final online = room.onlineCount;

    final Widget body;
    if (room.messages.isEmpty && room.isLoadingHistory) {
      body = const Center(child: CircularProgressIndicator());
    } else if (room.messages.isEmpty && room.historyError != null) {
      body = CommunityStateView(
        icon: PhosphorIconsRegular.warningCircle,
        title: 'Couldn’t load messages',
        subtitle: room.historyError,
        onRetry: () => ref.read(provider.notifier).retryHistory(),
      );
    } else if (room.messages.isEmpty) {
      body = const CommunityStateView(
        icon: PhosphorIconsRegular.chatsCircle,
        title: 'No messages yet',
        subtitle: 'Be the first to say something!',
      );
    } else {
      body = Column(
        children: [
          if (room.historyError != null)
            _HistoryBanner(onRetry: () => ref.read(provider.notifier).retryHistory()),
          Expanded(
            child: ChatMessageList(messages: room.messages, currentUserId: me),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        shape: Border(bottom: BorderSide(color: c.hairlineFaint)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleMedium),
            Text(
              online > 0 ? '$online member${online == 1 ? '' : 's'} online' : 'Connecting...',
              style: t.bodySmall?.copyWith(fontSize: 12, color: c.textMuted),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(child: body),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.hairlineFaint)),
            ),
            child: ChatInput(
              isJoined: room.isJoined,
              isConnected: room.isConnected,
              joinError: room.joinError,
              onSend: (text) => ref.read(provider.notifier).send(text),
            ),
          ),
        ],
      ),
    );
  }
}

/// Live messages are showing but the history before them didn't load.
class _HistoryBanner extends StatelessWidget {
  const _HistoryBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return ColoredBox(
      color: c.surfaceCard,
      child: Padding(
        padding: const EdgeInsets.only(left: ChummeSpace.s4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Couldn’t load earlier messages',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.textSecondary),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
