import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/auth/auth_session.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/chat_limits.dart';
import '../data/room_message.dart';
import '../data/short_ago.dart';
import '../providers/chat_room_controller.dart';
import '../providers/voice_recording.dart';
import '../widgets/chat_message_list_skeleton.dart';
import '../widgets/chumme_assistant_widgets.dart';
import '../widgets/message_actions.dart';
import '../widgets/message_translation_view.dart';
import '../widgets/pause_voice_when_hidden.dart';
import '../widgets/posts/post_card.dart';
import '../widgets/voice_message_bubble.dart';
import '../widgets/voice_note_controls.dart';

/// Emoji the row above the comment box adds with one tap.
const _quickEmoji = ['❤️', '🙌', '🔥', '👏', '😢', '😍', '😮', '😂'];

/// Opens [post] on its own page with its comments under it.
Future<void> openPost(
  BuildContext context, {
  required ChatRoomArgs room,
  required RoomMessage post,
  VoidCallback? onMore,
  ValueChanged<MessageAuthor>? onViewProfile,
  ValueChanged<RoomMessage>? onReport,
  Future<void> Function(RoomMessage)? onDelete,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => PostDetailPage(
      room: room,
      post: post,
      onMore: onMore,
      onViewProfile: onViewProfile,
      onReport: onReport,
      onDelete: onDelete,
    ),
  ),
);

/// One post with its comments, Instagram style: the post at the top (its
/// video plays here), then who said what and when, a heart to like each
/// comment, Reply, a row of quick emoji, and a box to add your own in words
/// or, with the mic, as a voice note.
///
/// Comments are the post's replies. They load when the page opens and arrive
/// live while it's open. Reply starts your comment with `@username`: comments
/// sit in one list under the post.
class PostDetailPage extends ConsumerStatefulWidget {
  const PostDetailPage({
    super.key,
    required this.room,
    required this.post,
    this.onMore,
    this.onViewProfile,
    this.onReport,
    this.onDelete,
  });

  final ChatRoomArgs room;

  /// The post as it was when opened, in case it leaves the feed.
  final RoomMessage post;
  final VoidCallback? onMore;
  final ValueChanged<MessageAuthor>? onViewProfile;
  final ValueChanged<RoomMessage>? onReport;
  final Future<void> Function(RoomMessage)? onDelete;

  @override
  ConsumerState<PostDetailPage> createState() => _PostDetailPageState();
}

class _PostDetailPageState extends ConsumerState<PostDetailPage> {
  late final _provider = chatRoomControllerProvider(widget.room);
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  /// A voice comment is being uploaded and sent.
  bool _isSendingVoice = false;

  /// The `@username` Reply last put in the box.
  String? _mention;

  /// The box holds only Reply's mention. The mic stays, so the answer can be
  /// spoken instead of typed.
  bool get _isMentionOnly => _mention != null && _text.text.trim() == _mention;

  /// Changing the text now would take the stop button away mid-take.
  bool get _isVoiceBusy => _isSendingVoice || ref.read(voiceRecordingProvider).isActive;

  String get _postId => widget.post.id;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    Future.microtask(() => ref.read(_provider.notifier).loadComments(_postId));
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
    final start = v.selection.isValid ? v.selection.start : v.text.length;
    final end = v.selection.isValid ? v.selection.end : v.text.length;
    _text.value = TextEditingValue(
      text: v.text.replaceRange(start, end, s),
      selection: TextSelection.collapsed(offset: start + s.length),
    );
  }

  void _reply(RoomMessage comment) {
    if (_isVoiceBusy) return;
    final username = comment.isAssistant
        ? ref.read(_provider).assistant.username
        : comment.author?.username ?? '';
    if (username.isEmpty) return _focus.requestFocus();
    _mention = '@$username';
    _text.value = TextEditingValue(
      text: '@$username ',
      selection: TextSelection.collapsed(offset: username.length + 2),
    );
    _focus.requestFocus();
  }

  /// Starts a comment that asks Chumme.
  void _askChumme() {
    if (_isVoiceBusy) return;
    final mention = '${ref.read(_provider).assistant.mention} ';
    if (!_text.text.contains(mention.trim())) {
      _mention = null;
      _text.value = TextEditingValue(
        text: mention + _text.text,
        selection: TextSelection.collapsed(offset: mention.length + _text.text.length),
      );
    }
    _focus.requestFocus();
  }

  void _send(RoomMessage post) {
    if (_text.text.trim().isEmpty) return;
    final sent = ref.read(_provider.notifier).sendComment(post, _text.text);
    if (!sent) {
      showChummeToast(context, 'You are offline. Try again once you reconnect.');
      return;
    }
    _text.clear();
    _scrollToNewest();
  }

  /// Comments the recorded [take] on [post], as an answer to whoever Reply
  /// named.
  Future<void> _sendTake(RoomMessage post, VoiceTake take) async {
    if (!mounted) return take.discard();
    final mention = _isMentionOnly ? _mention! : '';
    setState(() => _isSendingVoice = true);
    final error = await ref
        .read(_provider.notifier)
        .sendVoice(take, commentOn: post, mention: mention);
    if (!mounted) return;
    setState(() => _isSendingVoice = false);
    if (error != null) return showChummeToast(context, error);
    if (mention.isNotEmpty) _text.clear();
    _scrollToNewest();
  }

  /// The newest comment is at the bottom.
  void _scrollToNewest() {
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

  void _toggleLike(RoomMessage message) {
    final problem = ref
        .read(_provider.notifier)
        .toggleReaction(
          message,
          postLikeEmoji,
          onRefused: (reason) {
            if (mounted) showChummeToast(context, reason);
          },
        );
    if (problem != null) showChummeToast(context, problem);
  }

  Future<void> _commentActions(RoomMessage comment, String me) async {
    if (comment.isLocal) return;
    if (comment.isFrom(me)) {
      final delete = widget.onDelete;
      if (delete != null && await confirmDeleteMessage(context)) await delete(comment);
    } else {
      widget.onReport?.call(comment);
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
        (s) => [...s.messages, ...s.pins].where((p) => p.id == _postId).firstOrNull ?? widget.post,
      ),
    );
    final isPinned = ref.watch(_provider.select((s) => s.pins.any((p) => p.id == _postId)));
    final thread = ref.watch(_provider.select((s) => s.comments[_postId]));
    final isJoined = ref.watch(_provider.select((s) => s.isJoined));
    final isAdmin = ref.watch(_provider.select((s) => s.isAdmin));
    final chummeOn = ref.watch(_provider.select((s) => s.assistant.enabled));
    final chummeThinking = ref.watch(_provider.select((s) => s.chummeThinking.contains(_postId)));
    ref.listen(_provider.select((s) => s.chummeNotice), (_, notice) {
      if (notice != null) showChummeToast(context, notice.message);
    });
    final recording = ref.watch(voiceRecordingProvider);
    final canComment = isJoined && !post.isLocal;
    final isVoiceBusy = recording.isActive || _isSendingVoice;
    final canSendText = _text.text.trim().isNotEmpty && !_isMentionOnly && !isVoiceBusy;
    final likes = likesOf(post, myId);
    final caption = captionOf(post);
    final ownerName = post.author?.username.isNotEmpty == true
        ? post.author!.username
        : (post.author?.displayName ?? 'this post');
    final items = thread?.items ?? const <RoomMessage>[];
    final screenHeight = MediaQuery.sizeOf(context).height;

    final Widget comments;
    if (items.isEmpty && (thread == null || thread.isLoading)) {
      comments = const SliverToBoxAdapter(child: ChatMessageListSkeleton(count: 4));
    } else if (items.isEmpty && thread?.error != null) {
      comments = SliverToBoxAdapter(
        child: ChummeStateView(
          icon: PhosphorIconsRegular.warningCircle,
          title: 'Couldn’t load comments',
          subtitle: thread!.error,
          onRetry: () => ref.read(_provider.notifier).loadComments(_postId),
        ),
      );
    } else if (items.isEmpty) {
      comments = const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: ChummeSpace.s7),
          child: ChummeStateView(
            icon: PhosphorIconsRegular.chatCircle,
            title: 'No comments yet',
            subtitle: 'Start the conversation.',
          ),
        ),
      );
    } else {
      comments = SliverList.builder(
        itemCount: items.length,
        itemBuilder: (context, i) {
          final comment = items[i];
          return CommentRow(
            key: ValueKey(comment.id),
            comment: comment,
            isByPostAuthor: post.author != null && comment.isFrom(post.author!.id),
            likes: likesOf(comment, myId),
            onLike: comment.isLocal ? null : () => _toggleLike(comment),
            onReply: comment.isLocal ? null : () => _reply(comment),
            onLongPress: () => _commentActions(comment, myId),
            translatable: !comment.isFrom(myId),
            onPressAuthor: widget.onViewProfile,
            onRemoveFailed: comment.sendError == null
                ? null
                : () => ref.read(_provider.notifier).removeFailed(comment.id),
          );
        },
      );
    }

    final page = Scaffold(
      appBar: AppBar(
        title: const Text('Post'),
        shape: Border(bottom: BorderSide(color: c.hairlineFaint)),
      ),
      body: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              controller: _scroll,
              slivers: [
                SliverToBoxAdapter(
                  child: PostHeader(
                    post: post,
                    isPinned: isPinned,
                    onMore: widget.onMore,
                    onPressAuthor: widget.onViewProfile,
                  ),
                ),
                SliverToBoxAdapter(
                  child: PostBody(
                    post: post,
                    currentUserId: myId,
                    onDoubleTap: () => _toggleLike(post),
                    maxMediaHeight: screenHeight * 0.5,
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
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
                          onPressed: () => _toggleLike(post),
                        ),
                        PostActionButton(
                          icon: PhosphorIconsRegular.chatCircle,
                          color: c.textPrimary,
                          label: 'Comment',
                          count: post.replyCount,
                          onPressed: _focus.requestFocus,
                        ),
                      ],
                    ),
                  ),
                ),
                if (caption.isNotEmpty && !PostBody.isTextOnly(post))
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${post.author?.displayName ?? 'User'} ',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            TextSpan(text: caption),
                          ],
                        ),
                        style: t.bodyMedium?.copyWith(color: c.textPrimary, height: 1.35),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: ChummeSpace.s3),
                    child: Divider(height: 1, thickness: 0.5, color: c.hairlineFaint),
                  ),
                ),
                comments,
                if (chummeThinking) const SliverToBoxAdapter(child: ChummeThinkingRow()),
                const SliverToBoxAdapter(child: SizedBox(height: ChummeSpace.s3)),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.surfaceCard,
              border: Border(top: BorderSide(color: c.hairlineFaint)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (recording.isRecording)
                    Padding(
                      padding: const EdgeInsets.only(top: ChummeSpace.s3),
                      child: VoiceRecordingBar(remaining: recording.remaining ?? Duration.zero),
                    )
                  else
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
                                onTap: isJoined && !isVoiceBusy ? () => _insert(e) : null,
                                radius: 22,
                                child: Padding(
                                  padding: const EdgeInsets.all(ChummeSpace.s1),
                                  child: Text(
                                    e,
                                    style: const TextStyle(fontSize: ChummeType.displayMd),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      ChummeSpace.s3,
                      0,
                      ChummeSpace.s3,
                      ChummeSpace.s3,
                    ),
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
                            // A disabled box would swallow taps on the stop button
                            // if the socket dropped mid-take.
                            enabled: canComment || recording.isActive,
                            readOnly: isVoiceBusy,
                            minLines: 1,
                            maxLines: 4,
                            maxLength: 1000,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(post),
                            decoration: InputDecoration(
                              counterText: '',
                              isDense: true,
                              hintText: isJoined
                                  ? 'Add a comment for $ownerName...'
                                  : 'Connecting...',
                              prefixIcon: chummeOn && canComment && !isVoiceBusy
                                  ? IconButton(
                                      tooltip: 'Ask Chumme',
                                      onPressed: _askChumme,
                                      icon: const ChummeMark(size: 18),
                                    )
                                  : null,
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
                              suffixIcon: canSendText
                                  ? IconButton(
                                      tooltip: 'Post comment',
                                      onPressed: () => _send(post),
                                      color: c.brandPrimary,
                                      icon: const Icon(PhosphorIconsFill.paperPlaneRight, size: 22),
                                    )
                                  : VoiceNoteButton(
                                      enabled: canComment,
                                      maxDuration: isAdmin
                                          ? communityAdminVoiceMaxDuration
                                          : communityMemberVoiceMaxDuration,
                                      onTake: (take) => _sendTake(post, take),
                                      sendingLabel: _isSendingVoice
                                          ? 'Sending voice comment'
                                          : null,
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return PauseVoiceWhenHidden(
      onResume: () {
        final room = ref.read(_provider.notifier);
        if (room.mediaLinksStale) room.loadComments(_postId);
      },
      child: PopScope(
        // The room under this page shares the recorder: a take left running
        // would be stopped, and posted, from the room's own box.
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) silenceVoice(ref);
        },
        child: page,
      ),
    );
  }
}

/// One comment: photo, name, how long ago, the words or the voice note, Reply,
/// and a heart with its count on the right.
class CommentRow extends StatelessWidget {
  const CommentRow({
    super.key,
    required this.comment,
    required this.isByPostAuthor,
    required this.likes,
    required this.onLongPress,
    this.onLike,
    this.onReply,
    this.onPressAuthor,
    this.onRemoveFailed,
    this.translatable = false,
  });

  final RoomMessage comment;

  /// Offers "Translate": someone else's comment.
  final bool translatable;

  /// Marked "Author", as Instagram marks the poster's own replies.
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
    final isChumme = comment.isAssistant;
    final author = comment.author;
    final username = author?.username ?? '';
    final name = isChumme
        ? 'Chumme'
        : username.isNotEmpty
        ? username
        : (author?.displayName ?? 'User');
    final failed = comment.sendError;
    final voice = comment.voiceNote;
    // A voice note's stored text only names it, unless it answers someone.
    final words = voice == null ? comment.preview : captionOf(comment);
    final muted = t.bodySmall?.copyWith(fontSize: ChummeType.bodySm, color: c.textMuted);
    // Chumme has no profile to open.
    final pressAuthor = isChumme ? null : onPressAuthor;
    final Widget avatar = isChumme
        ? const ChummeAssistantAvatar()
        : ChummeAvatar(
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
                          if (isChumme)
                            const WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: EdgeInsets.only(left: ChummeSpace.s1),
                                child: ChummeAiBadge(),
                              ),
                            ),
                          TextSpan(
                            text: comment.isPending
                                ? '  Sending...'
                                : '  ${shortAgo(comment.createdAt)}',
                          ),
                          if (isByPostAuthor && !isChumme) const TextSpan(text: ' · Author'),
                        ],
                      ),
                      style: muted,
                    ),
                    if (words.isNotEmpty)
                      Text(
                        words,
                        style: t.bodyMedium?.copyWith(color: c.textPrimary, height: 1.35),
                      ),
                    if (voice != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s1),
                        child: VoiceMessageBubble(
                          messageId: comment.id,
                          note: voice,
                          isOwn: false,
                          dense: true,
                        ),
                      ),
                    if (translatable && voice == null) MessageTranslationView(message: comment),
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
