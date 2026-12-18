import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/toast.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/room_message.dart';
import '../../providers/chat_room_controller.dart';
import '../message_jump_controller.dart';
import 'post_card.dart';

/// A room's Posts feed: the Community Admin's photos, videos and
/// announcements, newest first, each with its likes and comments.
///
/// The admin gets a "Share something" row at the top that opens the post
/// composer, and a bar there while a post uploads. Pull down to refresh.
class PostsFeed extends StatefulWidget {
  const PostsFeed({
    super.key,
    required this.posts,
    required this.currentUserId,
    required this.onRefresh,
    required this.onToggleLike,
    required this.onOpenComments,
    this.isLoading = false,
    this.error,
    this.pinnedIds = const {},
    this.isAdmin = false,
    this.adminName,
    this.adminAvatar,
    this.postUpload,
    this.jump,
    this.onNewPost,
    this.onCancelUpload,
    this.onMore,
    this.onViewProfile,
  });

  /// Newest first.
  final List<RoomMessage> posts;
  final String currentUserId;
  final bool isLoading;
  final String? error;
  final Set<String> pinnedIds;

  /// The viewer may post.
  final bool isAdmin;
  final String? adminName;
  final String? adminAvatar;
  final PostUpload? postUpload;
  final MessageJumpController? jump;
  final Future<void> Function() onRefresh;
  final ValueChanged<RoomMessage> onToggleLike;
  final ValueChanged<RoomMessage> onOpenComments;
  final VoidCallback? onNewPost;
  final VoidCallback? onCancelUpload;
  final ValueChanged<RoomMessage>? onMore;
  final ValueChanged<MessageAuthor>? onViewProfile;

  @override
  State<PostsFeed> createState() => _PostsFeedState();
}

class _PostsFeedState extends State<PostsFeed> {
  final _scroll = ScrollController();
  final _keys = <String, GlobalKey>{};
  String? _highlightedId;
  Timer? _highlightTimer;

  @override
  void initState() {
    super.initState();
    widget.jump?.addListener(_onJumpRequest);
  }

  @override
  void didUpdateWidget(PostsFeed old) {
    super.didUpdateWidget(old);
    if (old.jump != widget.jump) {
      old.jump?.removeListener(_onJumpRequest);
      widget.jump?.addListener(_onJumpRequest);
    }
  }

  @override
  void dispose() {
    widget.jump?.removeListener(_onJumpRequest);
    _highlightTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _onJumpRequest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final id = widget.jump?.take();
      if (mounted && id != null) _scrollToPost(id);
    });
  }

  /// Same approach as the chat: rows far off aren't built, so jump to where
  /// the post should be by the average row height until it is.
  Future<void> _scrollToPost(String id) async {
    final posts = widget.posts;
    final index = posts.indexWhere((p) => p.id == id);
    if (index == -1) {
      showChummeToast(context, 'That post is too far back to show here.');
      return;
    }
    for (var tries = 0; tries < 5 && _keys[id]?.currentContext == null; tries++) {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      final average = (p.maxScrollExtent + p.viewportDimension) / (posts.length + 1);
      _scroll.jumpTo(((index + 1) * average).clamp(0.0, p.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final row = _keys[id]?.currentContext;
    if (row == null || !row.mounted) return;
    await Scrollable.ensureVisible(
      row,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
    if (!mounted) return;
    setState(() => _highlightedId = id);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _highlightedId = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final posts = widget.posts;
    final upload = widget.postUpload;

    if (posts.isEmpty && upload == null) {
      if (widget.isLoading) return const _FeedSkeleton();
      if (widget.error != null) {
        return ChummeStateView(
          icon: PhosphorIconsRegular.warningCircle,
          title: 'Couldn’t load posts',
          subtitle: widget.error,
          onRetry: widget.onRefresh,
        );
      }
      return widget.isAdmin
          ? ChummeStateView(
              icon: PhosphorIconsRegular.imageSquare,
              title: 'Share your first post',
              subtitle: 'Photos, videos and news you post here show up for everyone in the room.',
              actionLabel: 'Create post',
              onRetry: widget.onNewPost,
            )
          : const ChummeStateView(
              icon: PhosphorIconsRegular.imageSquare,
              title: 'No posts yet',
              subtitle: 'When the admin shares something, it shows up here.',
            );
    }

    final header = <Widget>[
      if (widget.isAdmin && widget.onNewPost != null)
        _ComposePrompt(
          name: widget.adminName,
          avatar: widget.adminAvatar,
          onTap: upload == null ? widget.onNewPost! : null,
        ),
      if (upload != null) _PostingBar(upload: upload, onCancel: widget.onCancelUpload),
    ];

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: ChummeSpace.s9),
        itemCount: header.length + posts.length,
        itemBuilder: (context, i) {
          if (i < header.length) return header[i];
          final post = posts[i - header.length];
          return PostCard(
            key: _keys.putIfAbsent(post.id, GlobalKey.new),
            post: post,
            currentUserId: widget.currentUserId,
            isPinned: widget.pinnedIds.contains(post.id),
            highlighted: post.id == _highlightedId,
            onToggleLike: () => widget.onToggleLike(post),
            onOpenComments: () => widget.onOpenComments(post),
            onMore: widget.onMore == null ? null : () => widget.onMore!(post),
            onPressAuthor: widget.onViewProfile,
          );
        },
      ),
    );
  }
}

/// "Share something with the room": the admin's way in to the composer.
class _ComposePrompt extends StatelessWidget {
  const _ComposePrompt({required this.onTap, this.name, this.avatar});

  final VoidCallback? onTap;
  final String? name;
  final String? avatar;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Material(
      color: c.surfaceCard,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4, vertical: ChummeSpace.s3),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.hairlineFaint)),
          ),
          child: Row(
            spacing: ChummeSpace.s3,
            children: [
              ChummeAvatar(src: avatar, name: name, size: ChummeAvatarSize.sm),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ChummeSpace.s4,
                    vertical: ChummeSpace.s3,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(ChummeRadius.pill),
                    border: Border.all(color: c.borderStrong),
                  ),
                  child: Text(
                    'Share something with the room...',
                    style: t.bodyMedium?.copyWith(color: c.textMuted),
                  ),
                ),
              ),
              Icon(PhosphorIconsRegular.image, color: c.brandPrimary),
            ],
          ),
        ),
      ),
    );
  }
}

/// A post on its way up: the photo's thumbnail, how far the upload has got,
/// and Cancel while it's still uploading.
class _PostingBar extends StatelessWidget {
  const _PostingBar({required this.upload, this.onCancel});

  final PostUpload upload;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final progress = upload.upload;
    final preview = upload.preview;
    final label = progress == null
        ? 'Posting...'
        : progress.isFinishing
        ? 'Finishing up...'
        : progress.fraction == null
        ? 'Preparing...'
        : 'Uploading ${progress.percent}%';
    return Semantics(
      liveRegion: true,
      label: label,
      child: Container(
        color: c.surfaceCard,
        padding: const EdgeInsets.fromLTRB(
          ChummeSpace.s4,
          ChummeSpace.s3,
          ChummeSpace.s2,
          ChummeSpace.s3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ChummeSpace.s2,
          children: [
            Row(
              spacing: ChummeSpace.s3,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox.square(
                    dimension: 40,
                    child: preview != null
                        ? Image.file(preview, fit: BoxFit.cover, cacheWidth: 120)
                        : ColoredBox(
                            color: c.bgCanvas,
                            child: Icon(PhosphorIconsRegular.filmStrip, color: c.textMuted),
                          ),
                  ),
                ),
                Expanded(child: Text(label, style: t.bodyMedium)),
                if (progress != null && onCancel != null)
                  TextButton(onPressed: onCancel, child: const Text('Cancel')),
              ],
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(ChummeRadius.pill),
              child: LinearProgressIndicator(
                minHeight: 3,
                value: progress?.isFinishing == true ? null : progress?.fraction,
                color: c.brandPrimary,
                backgroundColor: c.hairlineFaint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var i = 0; i < 2; i++)
          const Padding(
            padding: EdgeInsets.only(bottom: ChummeSpace.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: ChummeSpace.s3,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(ChummeSpace.s4, ChummeSpace.s3, ChummeSpace.s4, 0),
                  child: ChummeSkeletonBar(width: 140, height: 14),
                ),
                AspectRatio(
                  aspectRatio: 1,
                  child: ChummeSkeleton(label: 'Loading post', child: ChummeSkeletonBar(radius: 0)),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                  child: ChummeSkeletonBar(width: 220, height: 12),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
