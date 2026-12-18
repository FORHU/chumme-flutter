import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/files/device_files.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/dialogs.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../moderation/data/moderation_models.dart';
import '../data/chat_languages.dart';
import '../data/klipy_repository.dart';
import '../data/room_message.dart';
import '../providers/chat_language_provider.dart';
import '../providers/chat_room_controller.dart';
import '../providers/circle_actions.dart';
import '../providers/inline_video.dart';
import '../providers/voice_playback.dart';
import '../providers/voice_recording.dart';
import '../widgets/chat_input.dart';
import '../widgets/language_picker_dialog.dart';
import '../widgets/live_stream_section.dart';
import '../widgets/message_actions.dart';
import '../widgets/message_jump_controller.dart';
import '../widgets/pinned_messages_banner.dart';
import '../widgets/posts/post_sheets.dart';
import '../widgets/posts/posts_feed.dart';
import '../widgets/posts/post_card.dart';
import 'post_detail_page.dart';

/// A Circle room, Instagram style: everything anyone sends (words, a voice
/// note, a GIF, the admin's photos and videos) is a post in the room's feed,
/// newest at the top. Tapping a post opens it with its comments below.
///
/// The Community Admin can pin posts to the top for everyone. Also: the
/// room's YouTube live stream on top when it's live, translation, and Leave.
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

  /// The Circle creator, who gets admin-only media tools. The server's own
  /// answer (`join_room_success`) also counts the room's owner.
  final String communityAdminId;

  @override
  ConsumerState<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends ConsumerState<ChatRoomScreen> {
  final _jump = MessageJumpController();

  ChatRoomArgs get _args => (roomId: widget.roomId, roomName: widget.roomName);
  String get _title => widget.roomName.isEmpty ? 'Room' : widget.roomName;

  @override
  void dispose() {
    _jump.dispose();
    super.dispose();
  }

  /// Leave asks first; on success the Circle lists refresh and the room closes.
  Future<void> _leave() async {
    final ok = await showChummeConfirm(
      context,
      title: 'Leave Circle',
      message: 'Are you sure you want to leave $_title?',
      confirmLabel: 'Leave',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final left = await runCircleAction(
      context,
      () => ref.read(circleActionsProvider).leaveRoom(widget.roomId),
      failedTitle: 'Couldn’t leave',
      fallbackMessage: 'Could not leave circle.',
    );
    if (left && mounted) context.pop();
  }

  ChatRoomController get _controller => ref.read(chatRoomControllerProvider(_args).notifier);

  void _toggleLike(RoomMessage post) {
    final problem = _controller.toggleReaction(
      post,
      postLikeEmoji,
      onRefused: (reason) {
        if (mounted) showChummeToast(context, reason);
      },
    );
    if (problem != null) showChummeToast(context, problem);
  }

  void _viewProfile(MessageAuthor author) =>
      context.push(Routes.userLocation(author.id, username: author.username));

  void _report(RoomMessage m) => context.push(
    Routes.reportLocation(
      targetType: ReportTargetType.message,
      targetId: m.id,
      userId: m.author?.id ?? m.authorId,
      name: m.author?.name,
      username: m.author?.username,
      preview: m.preview,
    ),
  );

  Future<void> _delete(RoomMessage m) async {
    await runCircleAction(
      context,
      () => _controller.deleteMessage(m),
      failedTitle: 'Couldn’t delete',
      fallbackMessage: 'Please try again.',
    );
  }

  void _setPinned(RoomMessage post, bool pinned) {
    final problem = _controller.setPinned(
      post,
      pinned,
      onRefused: (reason) {
        if (mounted) showChummeToast(context, reason);
      },
    );
    if (problem != null) showChummeToast(context, problem);
  }

  /// The ⋯ menu on a post, here or on its own page.
  Future<void> _postOptions(BuildContext context, RoomMessage post) async {
    final room = ref.read(chatRoomControllerProvider(_args));
    final me = ref.read(currentUserProvider)?.id ?? '';
    final isOwn = post.isFrom(me);
    final action = await showPostOptions(
      context,
      isOwn: isOwn,
      canPin: room.isAdmin,
      isPinned: room.pins.any((p) => p.id == post.id),
    );
    if (!context.mounted) return;
    switch (action) {
      case PostAction.pin:
        _setPinned(post, true);
      case PostAction.unpin:
        _setPinned(post, false);
      case PostAction.viewProfile:
        if (post.author case final author? when author.id.isNotEmpty) _viewProfile(author);
      case PostAction.report:
        _report(post);
      case PostAction.delete:
        if (!await confirmDeleteMessage(context) || !context.mounted) return;
        await _delete(post);
        // Gone: leave its page, if we're on it.
        if (context.mounted && Navigator.of(context).canPop() && context != this.context) {
          Navigator.of(context).pop();
        }
      case null:
        break;
    }
  }

  void _open(RoomMessage post) {
    if (post.isLocal) return;
    openPost(
      context,
      room: _args,
      post: post,
      onMore: null,
      onViewProfile: _viewProfile,
      onReport: _report,
      onDelete: _delete,
    );
  }

  /// A pinned post: scroll the feed to it.
  void _onPinTap(RoomMessage post) => _jump.jumpTo(post.id);

  Future<void> _pickPhoto() async {
    final PickedImage? image;
    try {
      image = await ref.read(imagePickerDeviceProvider).pick();
    } on FormatException catch (e) {
      if (mounted) showChummeToast(context, e.message);
      return;
    }
    if (image == null || !mounted) return;
    final caption = await showPhotoPostSheet(context, image);
    if (caption == null || !mounted) return;
    final problem = await _controller.sendPhoto(image, caption: caption);
    if (problem != null && mounted) showChummeToast(context, problem);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    if (widget.roomId.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: const ChummeStateView(
          icon: PhosphorIconsRegular.warningCircle,
          title: 'Room not found',
        ),
      );
    }

    final provider = chatRoomControllerProvider(_args);
    final room = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final me = ref.watch(currentUserProvider)?.id ?? '';
    final isAdmin =
        room.isAdmin || (widget.communityAdminId.isNotEmpty && me == widget.communityAdminId);
    final online = room.onlineCount;

    ref.listen(provider.select((s) => s.postFailure), (_, failure) {
      if (failure != null) showChummeToast(context, failure.reason, title: 'Photo not posted');
    });

    final Widget body;
    if (room.messages.isEmpty && room.isLoadingHistory) {
      body = const PostsFeedSkeleton();
    } else if (room.messages.isEmpty && room.historyError != null) {
      body = ChummeStateView(
        icon: PhosphorIconsRegular.warningCircle,
        title: 'Couldn’t load posts',
        subtitle: room.historyError,
        onRetry: controller.retryHistory,
      );
    } else if (room.messages.isEmpty && room.postUpload == null) {
      body = const ChummeStateView(
        icon: PhosphorIconsRegular.imageSquare,
        title: 'No posts yet',
        subtitle: 'Anything you send here is posted for the whole room. Be the first!',
      );
    } else {
      body = Column(
        children: [
          if (room.historyError != null) _HistoryBanner(onRetry: controller.retryHistory),
          Expanded(
            child: PostsFeed(
              posts: room.messages,
              currentUserId: me,
              pinnedIds: {for (final p in room.pins) p.id},
              postUpload: room.postUpload,
              jump: _jump,
              onRefresh: controller.retryHistory,
              onToggleLike: _toggleLike,
              onOpen: _open,
              onCancelUpload: controller.cancelPhotoUpload,
              onMore: (post) => _postOptions(context, post),
              onViewProfile: _viewProfile,
              onRemoveFailed: controller.removeFailed,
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
                    _title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.titleMedium,
                  ),
                ),
                if (isAdmin) const _AdminBadge(),
              ],
            ),
            Text(
              online > 0 ? '$online member${online == 1 ? '' : 's'} online' : 'Connecting...',
              style: t.bodySmall?.copyWith(fontSize: ChummeType.bodySm, color: c.textMuted),
            ),
          ],
        ),
        actions: [
          if (widget.circleId case final circleId?)
            IconButton(
              tooltip: 'Community conversations and events',
              onPressed: () => context.push(Routes.communityHubLocation(circleId)),
              icon: const Icon(Icons.forum_outlined),
            ),
          const _LanguageButton(),
          IconButton(
            tooltip: 'Leave room',
            onPressed: _leave,
            icon: const Icon(PhosphorIconsRegular.signOut, color: ChummePalette.flame500),
          ),
          const SizedBox(width: ChummeSpace.s1),
        ],
      ),
      body: _PauseVoiceWhenHidden(
        onResume: controller.refreshMediaLinksIfStale,
        child: Column(
          children: [
            if (widget.liveVideoId case final videoId? when videoId.isNotEmpty)
              LiveStreamSection(videoId: videoId),
            PinnedMessagesBanner(
              pinned: room.pins,
              currentUserId: me,
              onJump: _onPinTap,
              onUnpin: isAdmin
                  ? (post) async {
                      if (await confirmUnpin(context)) _setPinned(post, false);
                    }
                  : null,
            ),
            Expanded(child: body),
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
                  isCommunityAdmin: isAdmin,
                  hintText: 'Share something with the room...',
                  onSend: controller.send,
                  onSendVoice: controller.sendVoice,
                  onSendVideo: controller.sendVideo,
                  videoUpload: room.videoUpload,
                  onCancelVideoUpload: controller.cancelVideoUpload,
                  onPickPhoto: isAdmin && room.postUpload == null ? _pickPhoto : null,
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

/// Marks the Community Admin in the room header.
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

/// Live posts are showing but the history before them didn't load.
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
                'Couldn’t load earlier posts',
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
