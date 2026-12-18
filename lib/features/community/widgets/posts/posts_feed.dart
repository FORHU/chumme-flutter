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

/// The room's feed, Instagram style: every post anyone sends, newest at the
/// top, each with its likes and comments. Tapping one opens it with its
/// comments.
///
/// A new post scrolls into view if it's yours or you're near the top;
/// otherwise a "New posts" pill offers to take you there.
class PostsFeed extends StatefulWidget {
  const PostsFeed({
    super.key,
    required this.posts,
    required this.currentUserId,
    required this.onRefresh,
    required this.onToggleLike,
    required this.onOpen,
    this.pinnedIds = const {},
    this.postUpload,
    this.jump,
    this.onCancelUpload,
    this.onMore,
    this.onViewProfile,
    this.onRemoveFailed,
  });

  /// Oldest first, as the room keeps them; shown newest first.
  final List<RoomMessage> posts;
  final String currentUserId;
  final Set<String> pinnedIds;
  final PostUpload? postUpload;
  final MessageJumpController? jump;
  final Future<void> Function() onRefresh;
  final ValueChanged<RoomMessage> onToggleLike;
  final ValueChanged<RoomMessage> onOpen;
  final VoidCallback? onCancelUpload;
  final ValueChanged<RoomMessage>? onMore;
  final ValueChanged<MessageAuthor>? onViewProfile;
  final ValueChanged<String>? onRemoveFailed;

  @override
  State<PostsFeed> createState() => _PostsFeedState();
}

class _PostsFeedState extends State<PostsFeed> {
  final _scroll = ScrollController();
  final _keys = <String, GlobalKey>{};
  String? _highlightedId;
  Timer? _highlightTimer;
  int _unseen = 0;

  @override
  void initState() {
    super.initState();
    widget.jump?.addListener(_onJumpRequest);
    _scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(PostsFeed old) {
    super.didUpdateWidget(old);
    if (old.jump != widget.jump) {
      old.jump?.removeListener(_onJumpRequest);
      widget.jump?.addListener(_onJumpRequest);
    }
    final posts = widget.posts;
    final newest = posts.lastOrNull;
    if (newest == null || newest.id == old.posts.lastOrNull?.id) return;
    if (posts.length <= old.posts.length) return;
    final nearTop = !_scroll.hasClients || _scroll.offset < 200;
    if (newest.isFrom(widget.currentUserId) || nearTop) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _toTop());
    } else {
      setState(() => _unseen++);
    }
  }

  @override
  void dispose() {
    widget.jump?.removeListener(_onJumpRequest);
    _highlightTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_unseen > 0 && _scroll.offset < 100) setState(() => _unseen = 0);
  }

  void _toTop() {
    if (!mounted) return;
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
    setState(() => _unseen = 0);
  }

  void _onJumpRequest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final id = widget.jump?.take();
      if (mounted && id != null) _scrollToPost(id);
    });
  }

  /// Rows far off aren't built, so jump to where the post should be by the
  /// average row height until it is, then let [Scrollable.ensureVisible]
  /// place it.
  Future<void> _scrollToPost(String id) async {
    final shown = widget.posts.reversed.toList();
    final index = shown.indexWhere((p) => p.id == id);
    if (index == -1) {
      showChummeToast(context, 'That post is too far back to show here.');
      return;
    }
    for (var tries = 0; tries < 5 && _keys[id]?.currentContext == null; tries++) {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      final average = (p.maxScrollExtent + p.viewportDimension) / shown.length;
      _scroll.jumpTo((index * average).clamp(0.0, p.maxScrollExtent));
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
    final shown = widget.posts.reversed.toList();
    final upload = widget.postUpload;
    final header = [
      if (upload != null) _PostingBar(upload: upload, onCancel: widget.onCancelUpload),
    ];

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: widget.onRefresh,
          child: ListView.builder(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: ChummeSpace.s4),
            itemCount: header.length + shown.length,
            itemBuilder: (context, i) {
              if (i < header.length) return header[i];
              final post = shown[i - header.length];
              return ChummeAppear(
                key: ValueKey(post.id),
                id: post.id,
                arriving: false,
                child: PostCard(
                  key: _keys.putIfAbsent(post.id, GlobalKey.new),
                  post: post,
                  currentUserId: widget.currentUserId,
                  isPinned: widget.pinnedIds.contains(post.id),
                  highlighted: post.id == _highlightedId,
                  onToggleLike: () => widget.onToggleLike(post),
                  onOpen: () => widget.onOpen(post),
                  onMore: widget.onMore == null || post.isLocal ? null : () => widget.onMore!(post),
                  onPressAuthor: widget.onViewProfile,
                  onRemoveFailed: widget.onRemoveFailed == null
                      ? null
                      : () => widget.onRemoveFailed!(post.id),
                ),
              );
            },
          ),
        ),
        if (_unseen > 0)
          Positioned(
            top: ChummeSpace.s3,
            left: 0,
            right: 0,
            child: Center(
              child: _NewPostsPill(count: _unseen, onTap: _toTop),
            ),
          ),
      ],
    );
  }
}

class _NewPostsPill extends StatelessWidget {
  const _NewPostsPill({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Material(
      color: c.brandPrimary,
      shape: const StadiumBorder(),
      elevation: 4,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4, vertical: ChummeSpace.s2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: ChummeSpace.s1,
            children: [
              Icon(PhosphorIconsBold.arrowUp, size: 16, color: c.textOnBrand),
              Text(
                count == 1 ? '1 new post' : '$count new posts',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(color: c.textOnBrand),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A photo on its way up: its thumbnail, how far the upload has got, and
/// Cancel while it's still uploading.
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
        margin: const EdgeInsets.only(bottom: ChummeSpace.s2),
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
                        : ColoredBox(color: c.bgCanvas),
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

/// Two placeholder posts while the feed loads.
class PostsFeedSkeleton extends StatelessWidget {
  const PostsFeedSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ChummeSkeleton(
      label: 'Loading posts',
      child: ListView(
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
                  AspectRatio(aspectRatio: 1.2, child: ChummeSkeletonBar(radius: 0)),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                    child: ChummeSkeletonBar(width: 220, height: 12),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
