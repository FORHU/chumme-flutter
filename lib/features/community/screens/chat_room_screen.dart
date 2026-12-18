import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/auth/auth_session.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/dialogs.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../moderation/data/moderation_models.dart';
import '../data/chat_languages.dart';
import '../data/klipy_repository.dart';
import '../providers/chat_language_provider.dart';
import '../providers/chat_room_controller.dart';
import '../providers/circle_actions.dart';
import '../providers/inline_video.dart';
import '../data/room_message.dart';
import '../widgets/message_actions.dart';
import '../widgets/message_jump_controller.dart';
import '../widgets/pinned_messages_banner.dart';
import '../widgets/posts/post_card.dart';
import '../widgets/posts/post_comments_sheet.dart';
import '../widgets/posts/post_composer_sheet.dart';
import '../widgets/posts/posts_feed.dart';
import '../providers/voice_playback.dart';
import '../providers/voice_recording.dart';
import '../widgets/chat_input.dart';
import '../widgets/chat_message_list.dart';
import '../widgets/chat_message_list_skeleton.dart';
import '../widgets/language_picker_dialog.dart';
import '../widgets/live_stream_section.dart';
import '../widgets/thread_sheet.dart';

/// A Circle chat room: history, live messages, replies and threads, pinned
/// messages, translation, voice notes (play and record), reporting, and the
/// composer. Port of RN `app/(tabs)/community/chat-room.tsx`.
///
/// Also: the room's YouTube live stream on top when it's live, and Leave.
class ChatRoomScreen extends ConsumerStatefulWidget {
  const ChatRoomScreen({
    super.key,
    required this.roomId,
    required this.roomName,
    this.liveVideoId,
    this.communityAdminId = '',
    this.circleId,
  });

  final String roomId;
  final String roomName;
  final String? circleId;

  /// The YouTube video streaming in the room, when it's live.
  final String? liveVideoId;

  /// The Circle creator, who gets admin-only media tools.
  final String communityAdminId;

  @override
  ConsumerState<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends ConsumerState<ChatRoomScreen> {
  bool _showPosts = true;
  final _chatJump = MessageJumpController();
  final _postJump = MessageJumpController();
  String get roomId => widget.roomId;
  String get roomName => widget.roomName;
  String? get circleId => widget.circleId;
  String? get liveVideoId => widget.liveVideoId;
  String get communityAdminId => widget.communityAdminId;

  @override
  void dispose() {
    _chatJump.dispose();
    _postJump.dispose();
    super.dispose();
  }

  /// Leave asks first; on success the Circle lists refresh and the room closes.
  Future<void> _leave(BuildContext context, WidgetRef ref, String title) async {
    final ok = await showChummeConfirm(
      context,
      title: 'Leave Circle',
      message: 'Are you sure you want to leave $title?',
      confirmLabel: 'Leave',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final left = await runCircleAction(
      context,
      () => ref.read(circleActionsProvider).leaveRoom(roomId),
      failedTitle: 'Couldn’t leave',
      fallbackMessage: 'Could not leave circle.',
    );
    if (left && context.mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final title = roomName.isEmpty ? 'Chat' : roomName;

    if (roomId.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: const ChummeStateView(
          icon: PhosphorIconsRegular.warningCircle,
          title: 'Room not found',
        ),
      );
    }

    final provider = chatRoomControllerProvider((roomId: roomId, roomName: roomName));
    final room = ref.watch(provider);
    ref.listen(provider.select((s) => s.postFailure), (previous, next) {
      if (next != null) showChummeToast(context, next.reason);
    });
    final controller = ref.read(provider.notifier);
    final me = ref.watch(currentUserProvider)?.id ?? '';
    final isCommunityAdmin = room.isAdmin;
    final online = room.onlineCount;
    final pins = room.pins;
    void pin(RoomMessage m, bool value) {
      final problem = controller.setPinned(
        m,
        value,
        onRefused: (reason) {
          if (context.mounted) showChummeToast(context, reason);
        },
      );
      if (problem != null) showChummeToast(context, problem);
    }

    void profile(MessageAuthor author) =>
        context.push(Routes.userLocation(author.id, username: author.username));
    void report(RoomMessage m) => context.push(
      Routes.reportLocation(
        targetType: ReportTargetType.message,
        targetId: m.id,
        userId: m.author?.id ?? m.authorId,
        name: m.author?.name,
        username: m.author?.username,
        preview: m.preview,
      ),
    );
    Future<void> delete(RoomMessage m) async {
      await runCircleAction(
        context,
        () => controller.deleteMessage(m),
        failedTitle: 'Couldn’t delete message',
        fallbackMessage: 'Please try again.',
      );
    }

    void comments(RoomMessage m) => showPostComments(
      context,
      room: (roomId: roomId, roomName: roomName),
      post: m,
      onViewProfile: profile,
      onReport: report,
      onDelete: delete,
    );

    final Widget body;
    if (_showPosts) {
      final user = ref.watch(currentUserProvider);
      body = PostsFeed(
        posts: room.posts,
        currentUserId: me,
        isAdmin: isCommunityAdmin,
        isLoading: room.isLoadingHistory,
        error: room.postsError,
        adminName: user?.displayName,
        adminAvatar: user?.avatarUrl,
        pinnedIds: pins.map((p) => p.id).toSet(),
        jump: _postJump,
        postUpload: room.postUpload,
        onCancelUpload: controller.cancelPostUpload,
        onRefresh: controller.retryPosts,
        onOpenComments: comments,
        onViewProfile: profile,
        onNewPost: () => showPostComposer(context, room: (roomId: roomId, roomName: roomName)),
        onToggleLike: (m) {
          final error = controller.toggleReaction(
            m,
            postLikeEmoji,
            onRefused: (reason) {
              if (context.mounted) showChummeToast(context, reason);
            },
          );
          if (error != null) showChummeToast(context, error);
        },
        onMore: (m) async {
          final action = await showMessageActions(
            context,
            message: m,
            canPin: isCommunityAdmin,
            isPinned: pins.any((p) => p.id == m.id),
            canViewProfile: m.author != null,
            canReport: !m.isFrom(me),
            canDelete: m.isFrom(me),
          );
          if (!context.mounted) return;
          switch (action) {
            case MessageAction.pin:
              pin(m, true);
            case MessageAction.unpin:
              pin(m, false);
            case MessageAction.reply:
              comments(m);
            case MessageAction.viewProfile:
              if (m.author != null) profile(m.author!);
            case MessageAction.report:
              report(m);
            case MessageAction.delete:
              if (await confirmDeleteMessage(context) && context.mounted) await delete(m);
            case null:
              break;
          }
        },
      );
    } else if (room.messages.isEmpty && room.isLoadingHistory) {
      body = const ChatMessageListSkeleton();
    } else if (room.messages.isEmpty && room.historyError != null) {
      body = ChummeStateView(
        icon: PhosphorIconsRegular.warningCircle,
        title: 'Couldn’t load messages',
        subtitle: room.historyError,
        onRetry: () => ref.read(provider.notifier).retryHistory(),
      );
    } else if (room.messages.isEmpty) {
      body = const ChummeStateView(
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
            child: ChatMessageList(
              messages: room.messages,
              currentUserId: me,
              onReply: controller.startReply,
              onOpenThread: (parent) => showThreadSheet(
                context,
                roomId: roomId,
                parent: parent,
                currentUserId: me,
                onReply: controller.startReply,
              ),
              pinned: pins,
              jump: _chatJump,
              onPin: isCommunityAdmin ? (m) => pin(m, true) : null,
              onUnpin: isCommunityAdmin
                  ? (id) => pin(pins.firstWhere((p) => p.id == id), false)
                  : null,
              onViewProfile: (author) =>
                  context.push(Routes.userLocation(author.id, username: author.username)),
              onToggleReaction: (m, emoji) {
                final problem = controller.toggleReaction(
                  m,
                  emoji,
                  onRefused: (reason) {
                    if (context.mounted) showChummeToast(context, reason);
                  },
                );
                if (problem != null) showChummeToast(context, problem);
              },
              onRemoveFailed: controller.removeFailed,
              onReport: (m) => context.push(
                Routes.reportLocation(
                  targetType: ReportTargetType.message,
                  targetId: m.id,
                  userId: m.author?.id ?? m.authorId,
                  name: m.author?.name,
                  username: m.author?.username,
                  preview: m.preview,
                ),
              ),
              onDelete: (m) async {
                await runCircleAction(
                  context,
                  () => controller.deleteMessage(m),
                  failedTitle: 'Couldn’t delete message',
                  fallbackMessage: 'Please try again.',
                );
              },
            ),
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
            Row(
              spacing: ChummeSpace.s2,
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.titleMedium,
                  ),
                ),
                if (isCommunityAdmin) const _AdminBadge(),
              ],
            ),
            Text(
              online > 0 ? '$online member${online == 1 ? '' : 's'} online' : 'Connecting...',
              style: t.bodySmall?.copyWith(fontSize: ChummeType.bodySm, color: c.textMuted),
            ),
          ],
        ),
        actions: [
          if (circleId != null)
            IconButton(
              tooltip: 'Community conversations and events',
              onPressed: () => context.push(Routes.communityHubLocation(circleId!)),
              icon: const Icon(Icons.forum_outlined),
            ),
          const _LanguageButton(),
          IconButton(
            tooltip: 'Leave room',
            onPressed: () => _leave(context, ref, title),
            icon: const Icon(PhosphorIconsRegular.signOut, color: ChummePalette.flame500),
          ),
          const SizedBox(width: ChummeSpace.s1),
        ],
      ),
      body: _PauseVoiceWhenHidden(
        onResume: controller.refreshMediaLinksIfStale,
        child: Column(
          children: [
            if (liveVideoId case final videoId? when videoId.isNotEmpty)
              LiveStreamSection(videoId: videoId),
            PinnedMessagesBanner(
              pinned: pins,
              currentUserId: me,
              onUnpin: isCommunityAdmin ? (m) => pin(m, false) : null,
              onJump: (m) {
                setState(() => _showPosts = m.isPost);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) (m.isPost ? _postJump : _chatJump).jumpTo(m.id);
                });
              },
            ),
            Row(
              children: [
                for (final posts in [true, false])
                  Expanded(
                    child: TextButton(
                      onPressed: () => setState(() => _showPosts = posts),
                      style: TextButton.styleFrom(
                        foregroundColor: _showPosts == posts ? c.brandPrimary : c.textMuted,
                        shape: const RoundedRectangleBorder(),
                        side: BorderSide(
                          color: _showPosts == posts ? c.brandPrimary : c.hairlineFaint,
                        ),
                      ),
                      child: Text(posts ? 'Posts' : 'Chat'),
                    ),
                  ),
              ],
            ),
            Expanded(child: body),
            if (!_showPosts)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.hairlineFaint)),
                ),
                // Lift the composer above the system nav bar (3-button / gesture)
                // when present; a no-op on devices without one.
                child: SafeArea(
                  top: false,
                  child: ChatInput(
                    isJoined: room.isJoined,
                    isConnected: room.isConnected,
                    joinError: room.joinError,
                    isCommunityAdmin: isCommunityAdmin,
                    onSend: controller.send,
                    onSendVoice: controller.sendVoice,
                    onSendVideo: controller.sendVideo,
                    videoUpload: room.videoUpload,
                    onCancelVideoUpload: controller.cancelVideoUpload,
                    replyingTo: room.replyingTo,
                    onCancelReply: controller.cancelReply,
                    onSendKlipy: ref.watch(klipyRepositoryProvider).isEnabled
                        ? (pick) => controller.sendKlipy(pick.item, query: pick.query)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Marks the Circle creator in the room header.
class _AdminBadge extends StatelessWidget {
  const _AdminBadge();

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Semantics(
      label: 'Community admin',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: c.brandPrimary.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          'Admin',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontSize: ChummeType.caption,
            height: 1.2,
            letterSpacing: 0,
            fontWeight: FontWeight.w600,
            color: c.brandPrimary,
          ),
        ),
      ),
    );
  }
}

/// The translation language, as a badge on the translate icon. Opens the
/// picker.
class _LanguageButton extends ConsumerWidget {
  const _LanguageButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final code = ref.watch(chatLanguageProvider);
    final language = findChatLanguage(code);
    final badge = language?.badge ?? code.toUpperCase();

    Future<void> pick() async {
      final picked = await showLanguagePicker(context, selected: code);
      if (picked != null) ref.read(chatLanguageProvider.notifier).set(picked);
    }

    return IconButton(
      tooltip: 'Translation language, ${language?.name ?? badge}',
      onPressed: pick,
      style: IconButton.styleFrom(backgroundColor: c.brandPrimary.withValues(alpha: 0.14)),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(PhosphorIconsRegular.translate, size: 20, color: c.pink300),
          Positioned(
            right: -10,
            bottom: -8,
            child: Container(
              constraints: const BoxConstraints(minWidth: 22),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: c.brandPrimary,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: c.bgApp, width: 1.5),
              ),
              child: Text(
                badge,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: ChummeType.caption,
                  height: 1.2,
                  letterSpacing: 0,
                  color: c.textOnBrand,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pauses voice playback, and abandons a voice take, when the room goes out of
/// sight. Switching tabs keeps the room mounted (RN pauses on blur for the same
/// reason), and a clip shouldn't carry on over another tab or with the app in
/// the background.
///
/// Back in the foreground it calls [onResume]: the room's media links may
/// have run out while it was away.
class _PauseVoiceWhenHidden extends ConsumerStatefulWidget {
  const _PauseVoiceWhenHidden({required this.child, this.onResume});

  final Widget child;
  final VoidCallback? onResume;

  @override
  ConsumerState<_PauseVoiceWhenHidden> createState() => _PauseVoiceWhenHiddenState();
}

class _PauseVoiceWhenHiddenState extends ConsumerState<_PauseVoiceWhenHidden> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _pause, onResume: () => widget.onResume?.call());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // go_router turns tickers off in the tabs that aren't showing. This runs
    // mid-build, where providers can't change, so the pause waits a frame.
    if (!TickerMode.valuesOf(context).enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pause());
    }
  }

  void _pause() {
    if (!mounted) return;
    if (ref.exists(voicePlaybackProvider)) ref.read(voicePlaybackProvider.notifier).pause();
    if (ref.exists(inlineVideoProvider)) {
      final open = ref.read(inlineVideoProvider);
      if (open != null) ref.read(inlineVideoProvider.notifier).stop(open);
    }
    // Leaving mid-take abandons it: the mic mustn't stay open for a room
    // that's out of sight, and the time limit would post the clip there.
    if (ref.exists(voiceRecordingProvider)) ref.read(voiceRecordingProvider.notifier).cancel();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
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
