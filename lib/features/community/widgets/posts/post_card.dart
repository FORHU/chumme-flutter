import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/link_preview.dart';
import '../../data/room_message.dart';
import '../../data/short_ago.dart';
import '../../data/web_preview.dart';
import '../klipy_message_bubble.dart';
import '../link_preview/message_body.dart';
import '../link_preview/web_link_card.dart';
import '../message_translation_view.dart';
import '../video_message_bubble.dart';
import '../voice_message_bubble.dart';

/// The emoji a like is. Likes are ordinary reactions, so a heart added any
/// other way counts too.
const postLikeEmoji = '❤️';

/// Likes on [message]: how many, and whether [userId] is one of them.
({int count, bool mine}) likesOf(RoomMessage message, String userId) {
  final heart = message.reactions.where((r) => r.emoji == postLikeEmoji).firstOrNull;
  return (count: heart?.userIds.length ?? 0, mine: heart?.by(userId) ?? false);
}

/// The text the app stores on a voice note, video or GIF so older builds show
/// something. It isn't a caption.
const _mediaPlaceholders = {'Voice Message', 'Video Message', 'GIF', 'Sticker'};

/// [post]'s caption: its text, unless the text only names its media.
String captionOf(RoomMessage post) {
  final text = post.content.trim();
  final hasMedia =
      post.imageNote != null ||
      post.videoNote != null ||
      post.voiceNote != null ||
      post.attachment != null;
  return hasMedia && _mediaPlaceholders.contains(text) ? '' : text;
}

/// One post in the room's feed, Instagram style: who posted and when, the
/// post itself, then likes, comments and the caption.
///
/// Tapping the post, the comment button or "View all comments" opens it with
/// its comments. Double-tapping a photo or text post likes it.
class PostCard extends StatelessWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    required this.onToggleLike,
    required this.onOpen,
    this.isPinned = false,
    this.highlighted = false,
    this.onMore,
    this.onPressAuthor,
    this.onRemoveFailed,
  });

  final RoomMessage post;
  final String currentUserId;
  final VoidCallback onToggleLike;

  /// Opens the post with its comments.
  final VoidCallback onOpen;
  final bool isPinned;

  /// Flashed after a jump from the pinned banner.
  final bool highlighted;

  /// The ⋯ menu. Null hides it.
  final VoidCallback? onMore;
  final ValueChanged<MessageAuthor>? onPressAuthor;

  /// "Remove" on our post the server refused.
  final VoidCallback? onRemoveFailed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final likes = likesOf(post, currentUserId);
    final comments = post.replyCount;
    final caption = captionOf(post);
    final name = post.author?.displayName ?? 'User';
    final isTextPost = PostBody.isTextOnly(post);
    final failed = post.sendError;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: ChummeSpace.s2),
      decoration: BoxDecoration(
        color: highlighted ? c.brandPrimary.withValues(alpha: 0.10) : c.surfaceCard,
        border: Border.symmetric(horizontal: BorderSide(color: c.hairlineFaint)),
      ),
      child: Opacity(
        opacity: post.isPending ? 0.6 : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostHeader(
              post: post,
              isPinned: isPinned,
              onMore: onMore,
              onPressAuthor: onPressAuthor,
            ),
            PostBody(
              post: post,
              currentUserId: currentUserId,
              onTap: onOpen,
              onDoubleTap: onToggleLike,
            ),
            if (failed != null)
              _NotSent(reason: failed, onRemove: onRemoveFailed)
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ChummeSpace.s1,
                  ChummeSpace.s1,
                  ChummeSpace.s3,
                  0,
                ),
                child: Row(
                  children: [
                    PostActionButton(
                      icon: likes.mine ? PhosphorIconsFill.heart : PhosphorIconsRegular.heart,
                      color: likes.mine ? c.brandPrimary : c.textPrimary,
                      label: likes.mine ? 'Unlike' : 'Like',
                      count: likes.count,
                      onPressed: post.isLocal ? null : onToggleLike,
                    ),
                    PostActionButton(
                      icon: PhosphorIconsRegular.chatCircle,
                      color: c.textPrimary,
                      label: 'Comments',
                      count: comments,
                      onPressed: post.isLocal ? null : onOpen,
                    ),
                  ],
                ),
              ),
            if (caption.isNotEmpty && !isTextPost)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$name ',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(text: caption),
                    ],
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyMedium?.copyWith(color: c.textPrimary, height: 1.35),
                ),
              ),
            // Someone else's words, in the language picked in the room header.
            if (caption.isNotEmpty && !post.isFrom(currentUserId))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
                child: MessageTranslationView(message: post),
              ),
            if (!post.isLocal)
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
                    onTap: onOpen,
                    borderRadius: BorderRadius.circular(ChummeRadius.sm),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s1),
                      child: Text(
                        comments == 0
                            ? 'Add a comment...'
                            : comments == 1
                            ? 'View 1 comment'
                            : 'View all ${groupedCount(comments)} comments',
                        style: t.bodySmall?.copyWith(
                          fontSize: ChummeType.bodySm,
                          color: c.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            else
              const SizedBox(height: ChummeSpace.s3),
          ],
        ),
      ),
    );
  }
}

/// Who posted, when, and whether it's pinned; the ⋯ menu on the right.
class PostHeader extends StatelessWidget {
  const PostHeader({
    super.key,
    required this.post,
    this.isPinned = false,
    this.onMore,
    this.onPressAuthor,
  });

  final RoomMessage post;
  final bool isPinned;
  final VoidCallback? onMore;
  final ValueChanged<MessageAuthor>? onPressAuthor;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final author = post.author;
    final name = author?.displayName ?? 'User';
    final when = post.isPending ? 'Posting...' : shortAgo(post.createdAt);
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

/// The post itself: a photo, a video, a voice note, a GIF, or, for a post
/// that's only words, the words, large.
///
/// [onTap] opens the post; [onDoubleTap] likes it, with a heart over it, on
/// a photo or text post. Video and voice keep their own taps for playback.
class PostBody extends StatefulWidget {
  const PostBody({
    super.key,
    required this.post,
    required this.currentUserId,
    this.onTap,
    this.onDoubleTap,
    this.maxMediaHeight,
  });

  final RoomMessage post;
  final String currentUserId;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;

  /// Caps a tall photo or video, as on the post's own page.
  final double? maxMediaHeight;

  /// A post with nothing but its text.
  static bool isTextOnly(RoomMessage post) =>
      post.imageNote == null &&
      post.videoNote == null &&
      post.voiceNote == null &&
      post.attachment == null;

  @override
  State<PostBody> createState() => _PostBodyState();
}

class _PostBodyState extends State<PostBody> with SingleTickerProviderStateMixin {
  late final _burst = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  void _doubleTap() {
    final like = widget.onDoubleTap;
    if (like == null || widget.post.isLocal) return;
    if (!likesOf(widget.post, widget.currentUserId).mine) like();
    if (!MediaQuery.disableAnimationsOf(context)) _burst.forward(from: 0);
  }

  Widget _tappable(Widget child) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: widget.onTap,
    onDoubleTap: widget.onDoubleTap == null ? null : _doubleTap,
    child: Stack(
      alignment: Alignment.center,
      children: [
        child,
        _HeartBurst(animation: _burst),
      ],
    ),
  );

  Widget _capped(Widget child) {
    final max = widget.maxMediaHeight;
    return max == null
        ? child
        : ConstrainedBox(
            constraints: BoxConstraints(maxHeight: max),
            child: child,
          );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final post = widget.post;

    if (post.imageNote case final image?) {
      return _tappable(_capped(_PostImage(postId: post.id, note: image)));
    }
    if (post.videoNote case final video?) {
      return _capped(
        VideoMessageBubble(messageId: post.id, note: video, isOwn: false, fullWidth: true),
      );
    }
    if (post.attachment case final gif?) {
      return _tappable(
        ColoredBox(
          color: c.bgCanvas,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s4),
            child: Center(child: KlipyMessageBubble(item: gif)),
          ),
        ),
      );
    }
    if (post.voiceNote case final voice?) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: VoiceMessageBubble(messageId: post.id, note: voice, isOwn: false),
        ),
      );
    }
    return _tappable(_TextPost(post: post, maxMediaHeight: widget.maxMediaHeight));
  }
}

/// Words with nothing else: short ones large on the brand colour, the way a
/// text post reads in a feed; long ones as plain readable text.
class _TextPost extends StatelessWidget {
  const _TextPost({required this.post, this.maxMediaHeight});

  final RoomMessage post;
  final double? maxMediaHeight;

  static const _shortLength = 140;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final text = post.content.trim();
    final hasLink = splitMessageByLinks(text).any((s) => s is LinkSegment);
    // A shared link reads as the words around it and a card for what it
    // opens, not as a wall of URL on the brand tile. Video links get their
    // player card from MessageBody; any other page gets a web card.
    if (text.length > _shortLength || hasLink) {
      final body = MessageBody(
        messageId: post.id,
        content: text,
        isOwn: false,
        style: t.bodyLarge?.copyWith(color: c.textPrimary, height: 1.4),
        textPadding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
        maxMediaHeight: maxMediaHeight,
      );
      // The player gets the post's whole width, so a video can run edge to
      // edge like an uploaded one.
      if (findPreviewableLink(text) != null) return body;
      final webLink = findWebLink(text);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ChummeSpace.s2,
        children: [
          // A post that's only the link needs no copy of it over the card.
          if (text != webLink) body,
          if (webLink != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
              child: WebLinkCard(url: webLink),
            ),
        ],
      );
    }
    return Container(
      constraints: const BoxConstraints(minHeight: 180),
      margin: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
      padding: const EdgeInsets.all(ChummeSpace.s6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ChummeRadius.md),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.brandIconGradStart, c.brandIconGradEnd],
        ),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: t.titleLarge?.copyWith(
          color: ChummePalette.white,
          fontWeight: FontWeight.w600,
          height: 1.3,
        ),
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
      label: 'Photo',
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

/// The heart that pops over a post on a double-tap like.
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
                shadows: [Shadow(blurRadius: 24, color: ChummePalette.shadow40)],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A heart or comment button with its count.
class PostActionButton extends StatelessWidget {
  const PostActionButton({
    super.key,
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
  final VoidCallback? onPressed;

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

class _NotSent extends StatelessWidget {
  const _NotSent({required this.reason, this.onRemove});

  final String reason;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s4, ChummeSpace.s2, ChummeSpace.s2, 0),
      child: Row(
        children: [
          const Icon(PhosphorIconsRegular.warningCircle, size: 16, color: ChummePalette.coral400),
          const SizedBox(width: ChummeSpace.s2),
          Expanded(
            child: Text(
              'Not posted: $reason',
              style: t.bodySmall?.copyWith(color: ChummePalette.coral400),
            ),
          ),
          if (onRemove != null) TextButton(onPressed: onRemove, child: const Text('Remove')),
        ],
      ),
    );
  }
}
