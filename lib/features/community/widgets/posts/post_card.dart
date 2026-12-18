import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/room_message.dart';
import '../../data/short_ago.dart';
import '../video_message_bubble.dart';

/// The emoji a like is. Likes are ordinary reactions, so a heart from the chat
/// menu counts too.
const postLikeEmoji = '❤️';

/// Likes on [message]: how many, and whether [userId] is one of them.
({int count, bool mine}) likesOf(RoomMessage message, String userId) {
  final heart = message.reactions.where((r) => r.emoji == postLikeEmoji).firstOrNull;
  return (count: heart?.userIds.length ?? 0, mine: heart?.by(userId) ?? false);
}

/// One post in a room's Posts feed: who posted it and when, its photo or
/// video, then likes, comments and the caption.
///
/// Tapping the photo, the comment button or "View all comments" opens the
/// comments. Double-tapping the photo likes it, with a heart over the photo.
class PostCard extends StatefulWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    required this.onToggleLike,
    required this.onOpenComments,
    this.isPinned = false,
    this.highlighted = false,
    this.onMore,
    this.onPressAuthor,
  });

  final RoomMessage post;
  final String currentUserId;
  final VoidCallback onToggleLike;
  final VoidCallback onOpenComments;
  final bool isPinned;

  /// Flashed after a jump from the pinned banner.
  final bool highlighted;

  /// The ⋯ menu. Null hides it.
  final VoidCallback? onMore;
  final ValueChanged<MessageAuthor>? onPressAuthor;

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> with SingleTickerProviderStateMixin {
  late final _burst = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  bool _captionOpen = false;

  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  void _doubleTapLike() {
    if (!likesOf(widget.post, widget.currentUserId).mine) widget.onToggleLike();
    if (!MediaQuery.disableAnimationsOf(context)) _burst.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final post = widget.post;
    final author = post.author;
    final name = author?.displayName ?? 'Admin';
    final likes = likesOf(post, widget.currentUserId);
    final comments = post.replyCount;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: ChummeSpace.s2),
      decoration: BoxDecoration(
        color: widget.highlighted ? c.brandPrimary.withValues(alpha: 0.10) : c.surfaceCard,
        border: Border.symmetric(horizontal: BorderSide(color: c.hairlineFaint)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            author: author,
            name: name,
            when: shortAgo(post.createdAt),
            isPinned: widget.isPinned,
            onMore: widget.onMore,
            onPressAuthor: widget.onPressAuthor,
          ),
          if (post.imageNote case final image?)
            GestureDetector(
              onTap: widget.onOpenComments,
              onDoubleTap: _doubleTapLike,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  _PostImage(postId: post.id, note: image),
                  _HeartBurst(animation: _burst),
                ],
              ),
            )
          else if (post.videoNote case final video?)
            VideoMessageBubble(messageId: post.id, note: video, isOwn: false, fullWidth: true),
          Padding(
            padding: const EdgeInsets.fromLTRB(ChummeSpace.s1, ChummeSpace.s1, ChummeSpace.s3, 0),
            child: Row(
              children: [
                _ActionButton(
                  icon: likes.mine ? PhosphorIconsFill.heart : PhosphorIconsRegular.heart,
                  color: likes.mine ? c.brandPrimary : c.textPrimary,
                  label: likes.mine ? 'Unlike' : 'Like',
                  count: likes.count,
                  onPressed: widget.onToggleLike,
                ),
                _ActionButton(
                  icon: PhosphorIconsRegular.chatCircle,
                  color: c.textPrimary,
                  label: 'Comments',
                  count: comments,
                  onPressed: widget.onOpenComments,
                ),
              ],
            ),
          ),
          if (post.content.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
              child: GestureDetector(
                onTap: () => setState(() => _captionOpen = !_captionOpen),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$name ',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(text: post.content.trim()),
                    ],
                  ),
                  maxLines: _captionOpen ? null : 3,
                  overflow: _captionOpen ? null : TextOverflow.ellipsis,
                  style: t.bodyMedium?.copyWith(color: c.textPrimary, height: 1.35),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              ChummeSpace.s4,
              ChummeSpace.s1,
              ChummeSpace.s4,
              ChummeSpace.s3,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: widget.onOpenComments,
                borderRadius: BorderRadius.circular(ChummeRadius.sm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s1),
                  child: Text(
                    comments == 0
                        ? 'Add a comment...'
                        : comments == 1
                        ? 'View 1 comment'
                        : 'View all ${groupedCount(comments)} comments',
                    style: t.bodySmall?.copyWith(fontSize: ChummeType.bodySm, color: c.textMuted),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.author,
    required this.name,
    required this.when,
    required this.isPinned,
    this.onMore,
    this.onPressAuthor,
  });

  final MessageAuthor? author;
  final String name;
  final String when;
  final bool isPinned;
  final VoidCallback? onMore;
  final ValueChanged<MessageAuthor>? onPressAuthor;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final author = this.author;
    final pressAuthor = onPressAuthor;
    final who = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: ChummeSpace.s3,
      children: [
        ChummeAvatar(src: author?.avatarUrl, name: name, size: ChummeAvatarSize.sm, ring: true),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                isPinned ? 'Pinned · $when' : when,
                style: t.bodySmall?.copyWith(
                  fontSize: ChummeType.caption,
                  color: isPinned ? c.brandPrimary : c.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ChummeSpace.s4,
        ChummeSpace.s3,
        ChummeSpace.s1,
        ChummeSpace.s3,
      ),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: author != null && author.id.isNotEmpty && pressAuthor != null
                  ? Semantics(
                      button: true,
                      label: 'View $name’s profile',
                      child: GestureDetector(onTap: () => pressAuthor(author), child: who),
                    )
                  : who,
            ),
          ),
          if (isPinned)
            Padding(
              padding: const EdgeInsets.only(right: ChummeSpace.s1),
              child: Icon(PhosphorIconsFill.pushPin, size: 16, color: c.brandPrimary),
            ),
          if (onMore != null)
            IconButton(
              tooltip: 'Post options',
              onPressed: onMore,
              color: c.textSecondary,
              icon: const Icon(PhosphorIconsBold.dotsThree, size: 22),
            ),
        ],
      ),
    );
  }
}

/// The photo, at its own shape when known, held between 4:5 and 1.91:1 like
/// a feed photo. Cached by post, since the signed link changes every hour.
class _PostImage extends StatelessWidget {
  const _PostImage({required this.postId, required this.note});

  final String postId;
  final ImageNote note;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final url = note.imageUrl;
    final placeholder = ColoredBox(
      color: c.bgCanvas,
      child: Center(child: Icon(PhosphorIconsRegular.image, size: 32, color: c.textMuted)),
    );
    final ratio = (note.aspectRatio ?? 1).clamp(0.8, 1.91);
    return Semantics(
      image: true,
      label: 'Post photo',
      child: AspectRatio(
        aspectRatio: ratio,
        child: url == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url,
                cacheKey: 'room-post-$postId',
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 150),
                placeholder: (_, _) => const ChummeSkeleton(
                  label: 'Loading photo',
                  child: ChummeSkeletonBar(radius: 0),
                ),
                errorWidget: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

/// The heart that pops over a photo on a double-tap like.
class _HeartBurst extends StatelessWidget {
  const _HeartBurst({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final v = animation.value;
          if (v == 0 || v == 1) return const SizedBox.shrink();
          // Grows past full size, settles, then fades.
          final scale = v < 0.3 ? Curves.easeOutBack.transform(v / 0.3) * 1.15 : 1.0;
          final opacity = v < 0.7 ? 1.0 : 1 - (v - 0.7) / 0.3;
          return Opacity(
            opacity: opacity,
            child: Transform.scale(
              scale: scale,
              child: const Icon(
                PhosphorIconsFill.heart,
                size: 96,
                color: ChummePalette.white,
                shadows: [Shadow(blurRadius: 24, color: Color(0x66000000))],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.count,
    required this.onPressed,
  });

  final IconData icon;
  final Color color;
  final String label;
  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: count > 0 ? '$label, $count' : label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(ChummeRadius.pill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: ChummeSpace.s2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icon(icon, size: 24, color: color),
              if (count > 0)
                Text(
                  groupedCount(count),
                  style: t.labelLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
