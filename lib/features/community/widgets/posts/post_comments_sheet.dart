import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../ds/chumme_theme.dart';
import '../../../../ds/sheets.dart';
import '../../../../ds/toast.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/room_message.dart';
import '../../data/short_ago.dart';
import '../../providers/chat_room_controller.dart';
import '../chat_message_list_skeleton.dart';
import '../message_actions.dart';
import 'post_card.dart';

/// Emoji the row above the comment box adds with one tap.
const _quickEmoji = ['❤️', '🙌', '🔥', '👏', '😢', '😍', '😮', '😂'];

/// A post's comments in a sheet over the feed, Instagram style: who said what
/// and when, a heart to like each one, Reply, and a box to add your own.
///
/// Comments are the post's replies. They load when the sheet opens and arrive
/// live while it's open. Reply starts your comment with `@username`: comments
/// sit in one flat list under the post.
Future<void> showPostComments(
  BuildContext context, {
  required ChatRoomArgs room,
  required RoomMessage post,
  ValueChanged<MessageAuthor>? onViewProfile,
  ValueChanged<RoomMessage>? onReport,
  Future<void> Function(RoomMessage)? onDelete,
}) => showChummeSheet<void>(
  context,
  maxHeightFactor: 0.82,
  builder: (_) => _PostCommentsSheet(
    room: room,
    postId: post.id,
    fallbackPost: post,
    onViewProfile: onViewProfile,
    onReport: onReport,
    onDelete: onDelete,
  ),
);

class _PostCommentsSheet extends ConsumerStatefulWidget {
  const _PostCommentsSheet({
    required this.room,
    required this.postId,
    required this.fallbackPost,
    this.onViewProfile,
    this.onReport,
    this.onDelete,
  });

  final ChatRoomArgs room;
  final String postId;

  /// The post as it was when the sheet opened, in case it leaves the feed.
  final RoomMessage fallbackPost;
  final ValueChanged<MessageAuthor>? onViewProfile;
  final ValueChanged<RoomMessage>? onReport;
  final Future<void> Function(RoomMessage)? onDelete;

  @override
  ConsumerState<_PostCommentsSheet> createState() => _PostCommentsSheetState();
}

class _PostCommentsSheetState extends ConsumerState<_PostCommentsSheet> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  late final _provider = chatRoomControllerProvider(widget.room);

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    Future.microtask(() => ref.read(_provider.notifier).loadComments(widget.postId));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _insert(String s) {
    final v = _text.value;
    final at = v.selection.isValid ? v.selection.start : v.text.length;
    final end = v.selection.isValid ? v.selection.end : v.text.length;
    final next = v.text.replaceRange(at, end, s);
    _text.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: at + s.length),
    );
  }

  void _reply(RoomMessage comment) {
    final username = comment.author?.username;
    if (username == null || username.isEmpty) return _focus.requestFocus();
    _text.value = TextEditingValue(
      text: '@$username ',
      selection: TextSelection.collapsed(offset: username.length + 2),
    );
    _focus.requestFocus();
  }

  void _send(RoomMessage post) {
    final sent = ref.read(_provider.notifier).sendComment(post, _text.text);
    if (!sent) {
      if (_text.text.trim().isNotEmpty) {
        showChummeToast(context, 'You are offline. Try again once you reconnect.');
      }
      return;
    }
    _text.clear();
    // Newest at the bottom, so show it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _like(RoomMessage comment) {
    final problem = ref
        .read(_provider.notifier)
        .toggleReaction(
          comment,
          postLikeEmoji,
          onRefused: (reason) {
            if (mounted) showChummeToast(context, reason);
          },
        );
    if (problem != null) showChummeToast(context, problem);
  }

  Future<void> _actions(RoomMessage comment, String me) async {
    final own = comment.isFrom(me);
    if (comment.isLocal) return;
    if (own && widget.onDelete != null) {
      if (await confirmDeleteMessage(context)) await widget.onDelete!(comment);
    } else if (!own && widget.onReport != null) {
      widget.onReport!(comment);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final me = ref.watch(currentUserProvider);
    final myId = me?.id ?? '';
    final post = ref.watch(
      _provider.select(
        (s) => s.posts.where((p) => p.id == widget.postId).firstOrNull ?? widget.fallbackPost,
      ),
    );
    final thread = ref.watch(_provider.select((s) => s.comments[widget.postId]));
    final isJoined = ref.watch(_provider.select((s) => s.isJoined));
    final ownerName = post.author?.displayName ?? 'this post';
    final items = thread?.items ?? const <RoomMessage>[];

    final Widget list;
    if (items.isEmpty && (thread == null || thread.isLoading)) {
      list = const ChatMessageListSkeleton(count: 4);
    } else if (items.isEmpty && thread?.error != null) {
      list = ChummeStateView(
        icon: PhosphorIconsRegular.warningCircle,
        title: 'Couldn’t load comments',
        subtitle: thread!.error,
        onRetry: () => ref.read(_provider.notifier).loadComments(widget.postId),
      );
    } else if (items.isEmpty) {
      list = const ChummeStateView(
        icon: PhosphorIconsRegular.chatCircle,
        title: 'No comments yet',
        subtitle: 'Start the conversation.',
      );
    } else {
      list = ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.only(top: ChummeSpace.s1, bottom: ChummeSpace.s3),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final comment = items[i];
          return _CommentRow(
            key: ValueKey(comment.id),
            comment: comment,
            isByPostAuthor:
                post.authorId != null && comment.isFrom(post.authorId ?? post.author?.id ?? ''),
            likes: likesOf(comment, myId),
            onLike: comment.isLocal ? null : () => _like(comment),
            onReply: comment.isLocal ? null : () => _reply(comment),
            onLongPress: () => _actions(comment, myId),
            onPressAuthor: widget.onViewProfile,
            onRemoveFailed: comment.sendError == null
                ? null
                : () => ref.read(_provider.notifier).removeFailed(comment.id),
          );
        },
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Comments',
            textAlign: TextAlign.center,
            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: ChummeSpace.s2),
        Divider(height: 1, thickness: 0.5, color: c.hairlineFaint),
        Flexible(child: list),
        Divider(height: 1, thickness: 0.5, color: c.hairlineFaint),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final e in _quickEmoji)
                Semantics(
                  button: true,
                  label: 'Add $e',
                  excludeSemantics: true,
                  child: InkResponse(
                    onTap: () => _insert(e),
                    radius: 22,
                    child: Padding(
                      padding: const EdgeInsets.all(ChummeSpace.s1),
                      child: Text(e, style: const TextStyle(fontSize: 26)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(ChummeSpace.s3, 0, ChummeSpace.s3, ChummeSpace.s3),
          child: Row(
            spacing: ChummeSpace.s3,
            children: [
              ChummeAvatar(
                src: me?.avatarUrl,
                name: me?.name ?? me?.username,
                size: ChummeAvatarSize.sm,
              ),
              Expanded(
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  enabled: isJoined,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(post),
                  decoration: InputDecoration(
                    counterText: '',
                    isDense: true,
                    hintText: isJoined ? 'Add a comment for $ownerName...' : 'Connecting...',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: ChummeSpace.s4,
                      vertical: ChummeSpace.s3,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(ChummeRadius.pill),
                      borderSide: BorderSide(color: c.borderStrong),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(ChummeRadius.pill),
                      borderSide: BorderSide(color: c.borderStrong),
                    ),
                    suffixIcon: _text.text.trim().isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Post comment',
                            onPressed: () => _send(post),
                            color: c.brandPrimary,
                            icon: const Icon(PhosphorIconsFill.paperPlaneRight, size: 22),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CommentRow extends StatelessWidget {
  const _CommentRow({
    super.key,
    required this.comment,
    required this.isByPostAuthor,
    required this.likes,
    required this.onLongPress,
    this.onLike,
    this.onReply,
    this.onPressAuthor,
    this.onRemoveFailed,
  });

  final RoomMessage comment;
  final bool isByPostAuthor;
  final ({int count, bool mine}) likes;
  final VoidCallback onLongPress;
  final VoidCallback? onLike;
  final VoidCallback? onReply;
  final ValueChanged<MessageAuthor>? onPressAuthor;
  final VoidCallback? onRemoveFailed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final author = comment.author;
    final name = author?.username.isNotEmpty == true
        ? author!.username
        : (author?.displayName ?? 'User');
    final failed = comment.sendError;
    final muted = t.bodySmall?.copyWith(fontSize: ChummeType.bodySm, color: c.textMuted);
    final pressAuthor = onPressAuthor;

    final avatar = ChummeAvatar(
      src: author?.avatarUrl,
      name: author?.displayName ?? name,
      size: ChummeAvatarSize.sm,
    );

    return InkWell(
      onLongPress: onLongPress,
      child: Opacity(
        opacity: comment.isPending ? 0.6 : 1,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            ChummeSpace.s4,
            ChummeSpace.s3,
            ChummeSpace.s2,
            ChummeSpace.s1,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: ChummeSpace.s3,
            children: [
              if (author != null && author.id.isNotEmpty && pressAuthor != null)
                GestureDetector(onTap: () => pressAuthor(author), child: avatar)
              else
                avatar,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: name,
                            style: TextStyle(fontWeight: FontWeight.w600, color: c.textPrimary),
                          ),
                          TextSpan(
                            text: comment.isPending
                                ? '  Sending...'
                                : '  ${shortAgo(comment.createdAt)}',
                          ),
                          if (isByPostAuthor) const TextSpan(text: ' · Author'),
                        ],
                      ),
                      style: muted,
                    ),
                    Text(
                      comment.content,
                      style: t.bodyMedium?.copyWith(color: c.textPrimary, height: 1.35),
                    ),
                    if (failed != null)
                      Row(
                        spacing: ChummeSpace.s2,
                        children: [
                          Flexible(
                            child: Text(
                              'Not sent: $failed',
                              style: muted?.copyWith(color: ChummePalette.coral400),
                            ),
                          ),
                          if (onRemoveFailed != null)
                            TextButton(onPressed: onRemoveFailed, child: const Text('Remove')),
                        ],
                      )
                    else if (onReply != null)
                      InkWell(
                        onTap: onReply,
                        borderRadius: BorderRadius.circular(ChummeRadius.sm),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s1),
                          child: Text('Reply', style: muted?.copyWith(fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ],
                ),
              ),
              Semantics(
                button: true,
                label: likes.mine ? 'Unlike comment' : 'Like comment',
                value: likes.count > 0 ? '${likes.count} likes' : null,
                excludeSemantics: true,
                child: InkResponse(
                  onTap: onLike,
                  radius: 24,
                  child: SizedBox(
                    width: 48,
                    child: Column(
                      spacing: 2,
                      children: [
                        Icon(
                          likes.mine ? PhosphorIconsFill.heart : PhosphorIconsRegular.heart,
                          size: 18,
                          color: likes.mine ? c.brandPrimary : c.textMuted,
                        ),
                        if (likes.count > 0)
                          Text(
                            groupedCount(likes.count),
                            style: muted?.copyWith(fontSize: ChummeType.caption),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
