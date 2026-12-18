import 'dart:async';
import 'dart:io';
import 'dart:math' show max;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../core/api/json.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/files/device_files.dart';
import '../../../core/files/file_upload_repository.dart';
import '../../../core/logging/logger.dart';
import '../data/chat_limits.dart';
import '../data/community_repository.dart';
import '../data/community_socket.dart';
import '../data/klipy_repository.dart';
import '../data/room_message.dart';
import 'media_links.dart';
import 'pinned_messages.dart';
import 'voice_recording.dart';

/// The route params a chat room opens with, like RN `chat-room.tsx`.
typedef ChatRoomArgs = ({String roomId, String roomName});

final chatRoomControllerProvider = NotifierProvider.autoDispose
    .family<ChatRoomController, ChatRoomState, ChatRoomArgs>(ChatRoomController.new);

/// A video on its way up: [sent] of [total] bytes. [total] is 0 until the
/// upload link is ready and the file's size is known.
class VideoUpload {
  const VideoUpload({this.sent = 0, this.total = 0});

  final int sent;
  final int total;

  /// 0..1, or null while the size isn't known yet.
  double? get fraction => total <= 0 ? null : (sent / total).clamp(0.0, 1.0);

  /// Every byte is with storage; the file is being registered.
  bool get isFinishing => total > 0 && sent >= total;

  /// Whole percent, which is as often as the composer redraws.
  int get percent => ((fraction ?? 0) * 100).floor();
}

/// A post's comments, loaded when its comment sheet first opens.
class CommentThread {
  const CommentThread({this.items = const [], this.isLoading = true, this.error});

  /// Oldest first, live ones and this device's pending ones at the end.
  final List<RoomMessage> items;
  final bool isLoading;
  final String? error;

  CommentThread copyWith({List<RoomMessage>? items, bool? isLoading, String? error}) =>
      CommentThread(
        items: items ?? this.items,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

/// A post on its way up. [upload] tracks the photo or video, null for a
/// caption-only post or once the file is up and the post is being sent.
class PostUpload {
  const PostUpload({this.upload, this.preview});

  final VideoUpload? upload;

  /// A photo post's local file, for the "Posting..." bar's thumbnail.
  final File? preview;
}

/// The server refused a post. A new object each time, so the screen hears
/// the same reason twice.
class PostFailure {
  PostFailure(this.reason);

  final String reason;
}

class ChatRoomState {
  const ChatRoomState({
    this.postFailure,
    this.messages = const [],
    this.isLoadingHistory = true,
    this.historyError,
    this.isConnected = false,
    this.isJoined = false,
    this.joinError,
    this.onlineCount = 0,
    this.replyingTo,
    this.videoUpload,
    this.posts = const [],
    this.postsError,
    this.pins = const [],
    this.isAdmin = false,
    this.comments = const {},
    this.postUpload,
  });

  /// The chat, oldest first. Posts are never in it.
  final List<RoomMessage> messages;

  /// The Posts feed, newest first.
  final List<RoomMessage> posts;

  /// Why the Posts feed didn't load.
  final String? postsError;

  /// Pinned messages (chat messages or posts), newest pin first. Everyone in
  /// the room sees the same ones.
  final List<RoomMessage> pins;

  /// The server counts this user as the room's Community Admin: they may post,
  /// pin, and upload video.
  final bool isAdmin;

  /// Loaded comment threads, by post id.
  final Map<String, CommentThread> comments;

  /// A post being uploaded and sent, if one is.
  final PostUpload? postUpload;

  /// The last post the server refused, for the screen to say why.
  final PostFailure? postFailure;
  final bool isLoadingHistory;

  /// Why the history didn't load. Live messages still arrive.
  final String? historyError;
  final bool isConnected;

  /// Messages can be sent only while this is true. See
  /// [CommunityRoomSocket.joined].
  final bool isJoined;

  /// The server's reason for refusing the join, if it did.
  final String? joinError;
  final int onlineCount;

  /// The message the next send replies to. Shown above the composer.
  final RoomMessage? replyingTo;

  /// The video being uploaded, if one is. Shown above the composer.
  final VideoUpload? videoUpload;

  static const _keep = Object();

  ChatRoomState copyWith({
    List<RoomMessage>? messages,
    bool? isLoadingHistory,
    Object? historyError = _keep,
    bool? isConnected,
    bool? isJoined,
    Object? joinError = _keep,
    int? onlineCount,
    Object? replyingTo = _keep,
    Object? videoUpload = _keep,
    List<RoomMessage>? posts,
    Object? postsError = _keep,
    List<RoomMessage>? pins,
    bool? isAdmin,
    Map<String, CommentThread>? comments,
    Object? postUpload = _keep,
    PostFailure? postFailure,
  }) => ChatRoomState(
    postFailure: postFailure ?? this.postFailure,
    posts: posts ?? this.posts,
    postsError: identical(postsError, _keep) ? this.postsError : postsError as String?,
    pins: pins ?? this.pins,
    isAdmin: isAdmin ?? this.isAdmin,
    comments: comments ?? this.comments,
    postUpload: identical(postUpload, _keep) ? this.postUpload : postUpload as PostUpload?,
    messages: messages ?? this.messages,
    isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
    historyError: identical(historyError, _keep) ? this.historyError : historyError as String?,
    isConnected: isConnected ?? this.isConnected,
    isJoined: isJoined ?? this.isJoined,
    joinError: identical(joinError, _keep) ? this.joinError : joinError as String?,
    onlineCount: onlineCount ?? this.onlineCount,
    replyingTo: identical(replyingTo, _keep) ? this.replyingTo : replyingTo as RoomMessage?,
    videoUpload: identical(videoUpload, _keep) ? this.videoUpload : videoUpload as VideoUpload?,
  );
}

/// One open Circle chat room: history over REST, then live messages over the
/// socket. Port of the data side of RN `app/(tabs)/community/chat-room.tsx`.
///
/// Order, as in RN:
/// 1. REST join (`POST /user-chat/join`), then the last 50 messages.
/// 2. Once history has loaded (or failed), the socket attaches and joins.
///    RN gates `useCommunitySocket` on `!isLoadingHistory` the same way, so a
///    live message can't land in a list the history is about to replace.
/// 3. Leaving the screen disposes this, which emits `leave_room`.
class ChatRoomController extends Notifier<ChatRoomState> {
  ChatRoomController(this.args);

  final ChatRoomArgs args;
  late CommunityRoomSocket _socket;

  /// Stops the running video upload. Null when there isn't one.
  CancelToken? _videoCancel;

  @override
  ChatRoomState build() {
    // Leaving the room drops the message anyway; stop spending data on it.
    ref.onDispose(() {
      _videoCancel?.cancel();
      _postCancel?.cancel();
    });
    final socket = CommunityRoomSocket(
      roomId: args.roomId,
      roomName: args.roomName,
      onMessage: _onIncoming,
      onPresence: _onPresence,
      onStatusChanged: _onSocketStatus,
      onReactions: _onReactions,
      onSendError: _onSendError,
      onPins: _onPins,
    );
    _socket = socket;
    ref.onDispose(socket.detach);
    // A video or poster wouldn't load: its link may have run out.
    ref.listen<int>(mediaLinkFailuresProvider, (_, _) {
      final at = _linksFetchedAt;
      if (at != null && clock.now().difference(at) >= _failureRefreshGap) refreshMediaLinks();
    });

    Future.microtask(() async {
      await _loadHistory();
      if (!ref.mounted) return;
      await socket.attach(ref.read(ensureRoomSocketProvider));
    });
    return const ChatRoomState();
  }

  Future<void> retryHistory() => _loadHistory();

  /// Media links are signed for an hour (chumme-api `getDownloadUrl`); this
  /// leaves ten minutes' slack for the clock and a video that's mid-load.
  static const mediaLinkLifetime = Duration(minutes: 50);

  /// A failed load only refetches when the links are at least this old, so a
  /// video that's broken for some other reason can't keep refetching.
  static const _failureRefreshGap = Duration(minutes: 2);

  /// When the links now in [ChatRoomState.messages] were signed. Live
  /// messages arrive signed later, so this is the oldest.
  DateTime? _linksFetchedAt;
  Future<void>? _refreshingLinks;

  bool get mediaLinksStale {
    final at = _linksFetchedAt;
    return at != null && clock.now().difference(at) >= mediaLinkLifetime;
  }

  /// Back from the background: links signed an hour ago no longer play.
  void refreshMediaLinksIfStale() {
    if (mediaLinksStale) refreshMediaLinks();
  }

  /// Fetches the latest page again and gives the messages already on screen
  /// their new links. Nothing else about them changes, and nothing is added
  /// or removed: live messages carry on as they are. One at a time.
  Future<void> refreshMediaLinks() =>
      _refreshingLinks ??= _refreshMediaLinks().whenComplete(() => _refreshingLinks = null);

  Future<void> _refreshMediaLinks() async {
    final startedAt = clock.now();
    final List<RoomMessage> fresh;
    try {
      final repo = ref.read(communityRepositoryProvider);
      final pages = await Future.wait([
        repo.roomMessages(args.roomId, kind: RoomMessageKind.chat),
        repo.roomMessages(args.roomId, kind: RoomMessageKind.posts),
      ]);
      fresh = [...pages[0], ...pages[1]];
    } on ApiException catch (e) {
      Log.warn('[ChatRoom] Could not refresh media links: ${e.message}');
      return;
    }
    if (!ref.mounted) return;
    _linksFetchedAt = startedAt;
    final byId = {for (final m in fresh) m.id: m};
    var changed = false;
    List<RoomMessage> relink(List<RoomMessage> list) => [
      for (final m in list)
        if (byId[m.id] case final f?) _withLinksFrom(m, f, () => changed = true) else m,
    ];
    final messages = relink(state.messages);
    final posts = relink(state.posts);
    final pins = relink(state.pins);
    if (changed) state = state.copyWith(messages: messages, posts: posts, pins: pins);
  }

  /// [m] with the media links from [fresh], keeping what we know that the
  /// server didn't send (a video's shape measured on this phone).
  static RoomMessage _withLinksFrom(RoomMessage m, RoomMessage fresh, void Function() onChange) {
    final video = m.videoNote;
    final freshVideo = fresh.videoNote;
    final voice = m.voiceNote;
    final freshVoice = fresh.voiceNote;
    final newVideo =
        video != null &&
            freshVideo != null &&
            (freshVideo.videoUrl != video.videoUrl || freshVideo.posterUrl != video.posterUrl)
        ? VideoNote(
            duration: freshVideo.duration,
            videoUrl: freshVideo.videoUrl ?? video.videoUrl,
            posterUrl: freshVideo.posterUrl ?? video.posterUrl,
            aspectRatio: freshVideo.aspectRatio ?? video.aspectRatio,
          )
        : null;
    final newVoice = voice != null && freshVoice != null && freshVoice.audioUrl != voice.audioUrl
        ? VoiceNote(
            duration: freshVoice.duration,
            waveform: freshVoice.waveform.isEmpty ? voice.waveform : freshVoice.waveform,
            audioUrl: freshVoice.audioUrl ?? voice.audioUrl,
          )
        : null;
    final image = m.imageNote;
    final freshImage = fresh.imageNote;
    final newImage =
        image != null && freshImage?.imageUrl != null && freshImage!.imageUrl != image.imageUrl
        ? ImageNote(
            imageUrl: freshImage.imageUrl,
            aspectRatio: freshImage.aspectRatio ?? image.aspectRatio,
          )
        : null;
    if (newVideo == null && newVoice == null && newImage == null) return m;
    onChange();
    return m.copyWith(videoNote: newVideo, voiceNote: newVoice, imageNote: newImage);
  }

  /// Makes the next send a reply to [message]. Ignored for a message the
  /// server hasn't echoed yet: its local id would reach the server as a
  /// parent it can't find.
  void startReply(RoomMessage message) {
    if (message.isLocal) return;
    state = state.copyWith(replyingTo: message);
  }

  void cancelReply() => state = state.copyWith(replyingTo: null);

  /// Shows the message straight away and emits it, as a reply if one is
  /// pending. Returns false, sending nothing, if the room isn't joined:
  /// posting a bubble for a message that can't leave the device is what made
  /// offline sends look delivered in RN. The reply stays pending in that case.
  bool send(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !state.isJoined) return false;
    final parent = state.replyingTo;
    final optimistic = RoomMessage.optimistic(
      content: trimmed,
      me: ref.read(currentUserProvider),
      parent: parent,
    );
    state = state.copyWith(messages: [...state.messages, optimistic], replyingTo: null);
    _outbox.add(_toChat);
    _socket.sendMessage(message: trimmed, parentMessageId: parent?.id);
    return true;
  }

  /// Sends a GIF or sticker picked from KLIPY, as a reply if one is pending.
  /// [query] is what the user searched for, passed on to KLIPY's share
  /// tracking. Returns false, sending nothing, if the room isn't joined.
  bool sendKlipy(KlipyItem item, {String query = ''}) {
    if (!state.isJoined) return false;
    final parent = state.replyingTo;
    final label = item.kind.label;
    final optimistic = RoomMessage.optimistic(
      content: label,
      me: ref.read(currentUserProvider),
      parent: parent,
      attachment: item,
    );
    state = state.copyWith(messages: [...state.messages, optimistic], replyingTo: null);
    _outbox.add(_toChat);
    _socket.sendMessage(
      message: label,
      parentMessageId: parent?.id,
      attachment: item.toAttachment(),
    );
    unawaited(ref.read(klipyRepositoryProvider).registerShare(item, query: query));
    return true;
  }

  /// Adds the user's [emoji] to [message], or takes it off if it's there.
  /// Shown straight away; the server's broadcast then settles the real list.
  /// Returns why nothing happened, or null. [onRefused] gets the server's
  /// reason if it says no, after the change has been rolled back.
  String? toggleReaction(
    RoomMessage message,
    String emoji, {
    void Function(String reason)? onRefused,
  }) {
    final me = ref.read(currentUserProvider)?.id;
    if (me == null || message.isLocal) return null;
    if (!state.isJoined) return 'You are offline. Try again once you reconnect.';

    final current = _find(message.id)?.reactions ?? message.reactions;
    final adding = !current.any((r) => r.emoji == emoji && r.by(me));
    if (adding && current.where((r) => r.by(me)).length >= maxReactionsPerUser) {
      return 'You can add up to $maxReactionsPerUser reactions to a message.';
    }

    _setReactions(message.id, MessageReaction.toggled(current, emoji, me));
    _socket.toggleReaction(
      messageId: message.id,
      emoji: emoji,
      onRefused: (reason) {
        if (!ref.mounted) return;
        // Undo only our own change; anything the room did meanwhile stays.
        final now = _find(message.id)?.reactions;
        if (now != null && now.any((r) => r.emoji == emoji && r.by(me)) == adding) {
          _setReactions(message.id, MessageReaction.toggled(now, emoji, me));
        }
        onRefused?.call(reason);
      },
    );
    return null;
  }

  /// [id] wherever the room shows it: chat, posts, pins or a comment thread.
  RoomMessage? _find(String id) =>
      [
        ...state.messages,
        ...state.posts,
        ...state.pins,
        for (final t in state.comments.values) ...t.items,
      ].where((m) => m.id == id).firstOrNull;

  /// [list] with [update] applied to [id], or [list] itself if it isn't there.
  static List<RoomMessage> _updated(
    List<RoomMessage> list,
    String id,
    RoomMessage Function(RoomMessage) update,
  ) {
    final i = list.indexWhere((m) => m.id == id);
    return i == -1 ? list : ([...list]..[i] = update(list[i]));
  }

  /// Applies [update] to [id] everywhere it's shown.
  void _updateEverywhere(String id, RoomMessage Function(RoomMessage) update) {
    state = state.copyWith(
      messages: _updated(state.messages, id, update),
      posts: _updated(state.posts, id, update),
      pins: _updated(state.pins, id, update),
      comments: {
        for (final MapEntry(:key, :value) in state.comments.entries)
          key: value.copyWith(items: _updated(value.items, id, update), error: value.error),
      },
    );
  }

  void _setReactions(String messageId, List<MessageReaction> reactions) =>
      _updateEverywhere(messageId, (m) => m.copyWith(reactions: reactions));

  void _onReactions(String messageId, List<MessageReaction> reactions) =>
      _setReactions(messageId, reactions);

  /// Uploads a recorded [take] and sends it as a voice note, as a reply if one
  /// is pending. Returns null once it's sent, or why it wasn't.
  ///
  /// The bubble appears after the upload, not before, as in RN: until the file
  /// is registered there is nothing to play. Joined-ness is checked again at
  /// that point, because the connection can drop during an upload.
  Future<String?> sendVoice(VoiceTake take) async {
    final String fileId;
    final String fileUrl;
    try {
      final uploaded = await ref
          .read(fileUploadRepositoryProvider)
          .upload(
            File(take.path),
            category: 'recordings',
            contentType: _voiceContentType,
            filename: take.path.split(RegExp(r'[/\\]')).last,
          );
      fileId = uploaded.id;
      fileUrl = uploaded.fileUrl;
    } on ApiException catch (e) {
      Log.warn('[ChatRoom] Voice upload failed: ${e.message}');
      return 'Could not send voice message: ${errorMessage(e)}';
    } catch (e, st) {
      Log.error('[ChatRoom] Voice upload failed', e, st);
      return 'Could not send voice message.';
    } finally {
      take.discard();
    }

    if (!ref.mounted) return null;
    if (!state.isJoined) {
      return 'You went offline before the voice message could send. Please try again.';
    }
    final parent = state.replyingTo;
    final optimistic = RoomMessage.optimistic(
      content: _voiceContent,
      me: ref.read(currentUserProvider),
      parent: parent,
      voiceNote: VoiceNote(
        duration: take.duration.toDouble(),
        waveform: take.waveform,
        audioUrl: fileUrl,
      ),
    );
    state = state.copyWith(messages: [...state.messages, optimistic], replyingTo: null);
    _outbox.add(_toChat);
    _socket.sendMessage(
      message: _voiceContent,
      parentMessageId: parent?.id,
      voiceMessageId: fileId,
      duration: take.duration,
      waveform: take.waveform,
    );
    return null;
  }

  /// Uploads a picked [video] and sends it as a video note, as a reply if one
  /// is pending. Returns null once it's sent or cancelled, or why it wasn't.
  /// A clip over [communityAdminVideoMaxDuration] is sent whole and the server
  /// keeps its first 30 seconds. Its bubble shows as processing, with nothing
  /// to play, until the echo brings the cut.
  ///
  /// [ChatRoomState.videoUpload] tracks the upload until it ends, so the
  /// composer can show how far it has got; [cancelVideoUpload] stops it.
  Future<String?> sendVideo(PickedVideo video) async {
    if (video.duration <= Duration.zero) return 'Could not read that video.';
    if (_videoCancel != null) return 'A video is already uploading.';

    // What the server will keep: the sending bubble shows the trimmed length.
    final trimmed = video.duration > communityAdminVideoMaxDuration;
    final kept = trimmed ? communityAdminVideoMaxDuration : video.duration;
    final duration = voiceDurationSeconds(kept);
    final cancel = _videoCancel = CancelToken();
    state = state.copyWith(videoUpload: const VideoUpload());
    final String fileId;
    final String fileUrl;
    try {
      final uploaded = await ref
          .read(fileUploadRepositoryProvider)
          .upload(
            video.file,
            category: 'videos',
            contentType: video.contentType,
            filename: video.file.path.split(RegExp(r'[/\\]')).last,
            onProgress: _onVideoProgress,
            cancelToken: cancel,
          );
      fileId = uploaded.id;
      fileUrl = uploaded.fileUrl;
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.cancelled) return null;
      Log.warn('[ChatRoom] Video upload failed: ${e.message}');
      return 'Could not send video: ${errorMessage(e)}';
    } catch (e, st) {
      Log.error('[ChatRoom] Video upload failed', e, st);
      return 'Could not send video.';
    } finally {
      _videoCancel = null;
      if (ref.mounted) state = state.copyWith(videoUpload: null);
    }

    if (!ref.mounted) return null;
    if (!state.isJoined) {
      return 'You went offline before the video message could send. Please try again.';
    }
    final parent = state.replyingTo;
    final optimistic = RoomMessage.optimistic(
      content: _videoContent,
      me: ref.read(currentUserProvider),
      parent: parent,
      // The upload is the whole clip; a trimmed one has nothing to play
      // until the server's cut comes back.
      videoNote: VideoNote(
        duration: duration.toDouble(),
        videoUrl: trimmed ? null : fileUrl,
        aspectRatio: video.aspectRatio,
        processing: trimmed,
      ),
    );
    state = state.copyWith(messages: [...state.messages, optimistic], replyingTo: null);
    _outbox.add(_toChat);
    _socket.sendMessage(
      message: _videoContent,
      parentMessageId: parent?.id,
      videoMessageId: fileId,
      duration: duration,
    );
    return null;
  }

  /// Stops the video upload, if one is running. Nothing is sent.
  void cancelVideoUpload() => _videoCancel?.cancel();

  // ---------------------------------------------------------------- Posts

  /// Stops the running post upload. Null when there isn't one.
  CancelToken? _postCancel;

  /// Uploads [image] or [video], if given, and posts it to the Posts feed
  /// with [caption]. Community Admins only. Returns null once it's sent or
  /// cancelled, or why it wasn't.
  ///
  /// There's no optimistic card: [ChatRoomState.postUpload] shows a
  /// "Posting..." bar until the server's echo puts the post at the top.
  Future<String?> createPost({String caption = '', PickedImage? image, PickedVideo? video}) async {
    final text = caption.trim();
    if (text.isEmpty && image == null && video == null) {
      return 'Add a caption, a photo or a video.';
    }
    if (!state.isAdmin) return 'Only the community admin can post here.';
    if (state.postUpload != null) return 'A post is already on its way.';
    if (!state.isJoined) return 'You are offline. Try again once you reconnect.';

    String? imageId;
    String? videoId;
    int? duration;
    if (image != null || video != null) {
      final cancel = _postCancel = CancelToken();
      state = state.copyWith(
        postUpload: PostUpload(upload: const VideoUpload(), preview: image?.file),
      );
      try {
        final file = image?.file ?? video!.file;
        final uploaded = await ref
            .read(fileUploadRepositoryProvider)
            .upload(
              file,
              category: image != null ? 'images' : 'videos',
              contentType: image?.contentType ?? video!.contentType,
              filename: file.path.split(RegExp(r'[/\\]')).last,
              onProgress: _onPostProgress,
              cancelToken: cancel,
            );
        if (image != null) {
          imageId = uploaded.id;
        } else {
          videoId = uploaded.id;
          final kept = video!.duration > communityAdminVideoMaxDuration
              ? communityAdminVideoMaxDuration
              : video.duration;
          duration = voiceDurationSeconds(kept);
        }
      } on ApiException catch (e) {
        if (ref.mounted) state = state.copyWith(postUpload: null);
        if (e.kind == ApiErrorKind.cancelled) return null;
        Log.warn('[ChatRoom] Post upload failed: ${e.message}');
        return 'Could not post: ${errorMessage(e)}';
      } catch (e, st) {
        Log.error('[ChatRoom] Post upload failed', e, st);
        if (ref.mounted) state = state.copyWith(postUpload: null);
        return 'Could not post.';
      } finally {
        _postCancel = null;
      }
    }

    if (!ref.mounted) return null;
    if (!state.isJoined) {
      state = state.copyWith(postUpload: null);
      return 'You went offline before the post could send. Please try again.';
    }
    // Sending: the bar stays, without progress, until the echo.
    state = state.copyWith(postUpload: PostUpload(preview: image?.file));
    _outbox.add(_toPosts);
    _socket.sendMessage(
      message: text,
      isPost: true,
      imageMessageId: imageId,
      videoMessageId: videoId,
      duration: duration,
    );
    return null;
  }

  /// Stops the post's upload, if it's still uploading. Nothing is posted.
  void cancelPostUpload() => _postCancel?.cancel();

  void _onPostProgress(int sent, int total) {
    final now = state.postUpload;
    if (!ref.mounted || _postCancel == null || now == null) return;
    final next = VideoUpload(sent: sent, total: total);
    if (now.upload?.percent == next.percent && now.upload?.total == total) return;
    state = state.copyWith(postUpload: PostUpload(upload: next, preview: now.preview));
  }

  /// Loads [post]'s Posts feed again, and the pins with it.
  Future<void> retryPosts() => _loadHistory();

  // ------------------------------------------------------------- Comments

  /// Fetches [postId]'s comments, keeping any that arrived live meanwhile.
  Future<void> loadComments(String postId) async {
    final current = state.comments[postId];
    _setThread(postId, (current ?? const CommentThread()).copyWith(isLoading: true));
    try {
      final fetched = await ref
          .read(communityRepositoryProvider)
          .threadReplies(args.roomId, postId);
      if (!ref.mounted) return;
      final now = state.comments[postId] ?? const CommentThread();
      final ids = {for (final m in fetched) m.id};
      _setThread(
        postId,
        CommentThread(
          items: [...fetched, ...now.items.where((m) => !ids.contains(m.id))],
          isLoading: false,
        ),
      );
    } on ApiException catch (e) {
      if (!ref.mounted) return;
      final now = state.comments[postId] ?? const CommentThread();
      _setThread(postId, now.copyWith(isLoading: false, error: errorMessage(e)));
    }
  }

  void _setThread(String postId, CommentThread thread) =>
      state = state.copyWith(comments: {...state.comments, postId: thread});

  /// Comments on [post], shown straight away. Returns false, sending nothing,
  /// if the room isn't joined.
  bool sendComment(RoomMessage post, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !state.isJoined || post.isLocal) return false;
    final optimistic = RoomMessage.optimistic(
      content: trimmed,
      me: ref.read(currentUserProvider),
      parent: post,
    );
    final thread = state.comments[post.id] ?? const CommentThread(isLoading: false);
    _setThread(post.id, thread.copyWith(items: [...thread.items, optimistic], error: thread.error));
    _outbox.add(post.id);
    _socket.sendMessage(message: trimmed, parentMessageId: post.id);
    return true;
  }

  // ----------------------------------------------------------------- Pins

  /// Pins [message] to the top of the room for everyone, or unpins it.
  /// Community Admins only. Shown straight away; the server's broadcast then
  /// settles the list. Returns why nothing happened, or null. [onRefused]
  /// gets the server's reason if it says no, after the change is rolled back.
  String? setPinned(
    RoomMessage message,
    bool pinned, {
    void Function(String reason)? onRefused,
  }) {
    if (!state.isAdmin) return 'Only the community admin can pin messages.';
    if (message.isLocal) return null;
    if (!state.isJoined) return 'You are offline. Try again once you reconnect.';
    final before = state.pins;
    final isPinned = before.any((p) => p.id == message.id);
    if (pinned == isPinned) return null;
    if (pinned && before.length >= maxPinnedMessages) {
      return 'A room can have up to $maxPinnedMessages pinned messages. Unpin one first.';
    }
    state = state.copyWith(
      pins: pinned ? [message, ...before] : before.where((p) => p.id != message.id).toList(),
    );
    _socket.setPinned(
      messageId: message.id,
      pinned: pinned,
      onRefused: (reason) {
        if (!ref.mounted) return;
        unawaited(_reloadPins());
        onRefused?.call(reason);
      },
    );
    return null;
  }

  Future<void> _reloadPins() async {
    try {
      final pins = await ref.read(communityRepositoryProvider).pinnedMessages(args.roomId);
      if (ref.mounted) state = state.copyWith(pins: pins);
    } on ApiException catch (e) {
      Log.warn('[ChatRoom] Could not load pins: ${e.message}');
    }
  }

  void _onPins(List<RoomMessage> pins) => state = state.copyWith(pins: pins);

  // --------------------------------------------------------------- Outbox

  /// Where each send still waiting on the server went, oldest first: the
  /// chat, the Posts feed, or a post's comments (by the post's id). The
  /// server answers in order, so a refusal belongs to the first.
  final _outbox = <String>[];
  static const _toChat = '#chat';
  static const _toPosts = '#posts';

  /// Dio reports every chunk; the room redraws when the whole percent moves,
  /// or the screen would rebuild hundreds of times per clip. On a slow link a
  /// percent can take many seconds, so moving bytes also redraw once a
  /// second: the composer reads a long silence as a stalled upload.
  void _onVideoProgress(int sent, int total) {
    if (!ref.mounted || _videoCancel == null) return;
    final next = VideoUpload(sent: sent, total: total);
    final now = state.videoUpload;
    final quiet =
        now != null &&
        now.total == total &&
        now.percent == next.percent &&
        now.isFinishing == next.isFinishing;
    if (quiet && (now.sent == sent || _sinceProgress.elapsed < const Duration(seconds: 1))) {
      return;
    }
    _sinceProgress.reset();
    state = state.copyWith(videoUpload: next);
  }

  final _sinceProgress = Stopwatch()..start();

  /// Removes one of our own messages from the room.
  ///
  /// The server deletes the row but sends no socket event, so other members
  /// keep seeing it until their next history load. Replies aren't removed:
  /// the API sets their parent id null, and they show as top-level messages
  /// the next time history loads.
  Future<void> deleteMessage(RoomMessage message) async {
    // Optimistic bubbles have a local id the server has never seen.
    if (message.isLocal) return;
    await ref.read(communityRepositoryProvider).deleteMessage(message.id);
    if (!ref.mounted) return;

    final replyingTo = state.replyingTo;
    List<RoomMessage> without(List<RoomMessage> list) =>
        list.where((m) => m.id != message.id).toList();
    // A comment: its post has one fewer.
    final postId = message.parentMessageId;
    final thread = postId == null ? null : state.comments[postId];
    var posts = without(state.posts);
    if (thread != null && thread.items.any((m) => m.id == message.id)) {
      posts = _updated(posts, postId!, (p) => p.copyWith(replyCount: max(0, p.replyCount - 1)));
    }
    state = state.copyWith(
      messages: without(state.messages),
      posts: posts,
      // The pin goes with the message on the server.
      pins: without(state.pins),
      comments: {
        for (final MapEntry(:key, :value) in state.comments.entries)
          if (key != message.id) key: value.copyWith(items: without(value.items), error: value.error),
      },
      replyingTo: replyingTo?.id == message.id ? null : replyingTo,
    );
  }

  /// The text RN puts on a voice message, which the server stores as content.
  static const _voiceContent = 'Voice Message';
  static const _voiceContentType = 'audio/mp4';
  static const _videoContent = 'Video Message';

  /// The chat, the Posts feed and the pins, side by side. Each fails on its
  /// own: a feed that won't load doesn't take the chat down with it.
  Future<void> _loadHistory() async {
    state = state.copyWith(isLoadingHistory: true, historyError: null, postsError: null);
    final repo = ref.read(communityRepositoryProvider);
    try {
      await repo.joinRoom(args.roomId);
    } on ApiException catch (e) {
      Log.warn('[ChatRoom] Failed to join: ${e.message}');
      if (!ref.mounted) return;
      final reason = errorMessage(e);
      state = state.copyWith(isLoadingHistory: false, historyError: reason, postsError: reason);
      return;
    }
    final fetchedAt = clock.now();
    final (chat, posts, pins) = await (
      _attempt(() => repo.roomMessages(args.roomId, kind: RoomMessageKind.chat)),
      _attempt(() => repo.roomMessages(args.roomId, kind: RoomMessageKind.posts)),
      _attempt(() => repo.pinnedMessages(args.roomId)),
    ).wait;
    if (!ref.mounted) return;
    _linksFetchedAt = fetchedAt;

    // On a retry the socket is already live; keep what it delivered meanwhile.
    var messages = state.messages;
    if (chat.$1 case final history?) {
      final ids = {for (final m in history) m.id};
      messages = [...history, ...messages.where((m) => !ids.contains(m.id))];
    }
    var feed = state.posts;
    if (posts.$1 case final fetched?) {
      // History is oldest first; the feed is newest first.
      final ids = {for (final m in fetched) m.id};
      feed = [...feed.where((m) => !ids.contains(m.id)), ...fetched.reversed];
    }
    if (pins.$2 case final e?) Log.warn('[ChatRoom] Failed to load pins: ${e.message}');
    state = state.copyWith(
      messages: messages,
      posts: feed,
      pins: pins.$1,
      isLoadingHistory: false,
      historyError: chat.$2 == null ? null : errorMessage(chat.$2!),
      postsError: posts.$2 == null ? null : errorMessage(posts.$2!),
    );
  }

  static Future<(List<RoomMessage>?, ApiException?)> _attempt(
    Future<List<RoomMessage>> Function() load,
  ) async {
    try {
      return (await load(), null);
    } on ApiException catch (e) {
      return (null, e);
    }
  }

  /// RN `handleIncomingMessage`. The server echoes our own messages back; the
  /// echo replaces the oldest optimistic bubble. Changes from RN:
  /// - A message whose id is already in the list is dropped, not duplicated.
  /// - Our own message with no optimistic bubble (sent from another device)
  ///   is shown. RN dropped it.
  /// - A reply bumps its parent's reply count. History files replies under
  ///   their thread, so without this "N replies" is behind until a reload.
  ///
  /// Posts go to the top of the feed and comments under their post; neither
  /// ever lands in the chat.
  void _onIncoming(RoomMessage incoming) {
    final me = ref.read(currentUserProvider)?.id;
    final own = me != null && incoming.isFrom(me);
    if (incoming.isPost) return _onIncomingPost(incoming, own);
    final postId = incoming.parentMessageId;
    if (postId != null &&
        (incoming.parentIsPost || state.posts.any((p) => p.id == postId))) {
      return _onIncomingComment(incoming, postId, own);
    }

    var messages = state.messages;
    if (messages.any((m) => m.id == incoming.id)) return;

    var message = incoming;
    final parentId = message.parentMessageId;
    final p = parentId == null ? -1 : messages.indexWhere((m) => m.id == parentId);
    if (p != -1) {
      final parent = messages[p];
      if (message.parentMessage == null) message = message.copyWith(parentMessage: parent);
      messages = [...messages]..[p] = parent.copyWith(replyCount: parent.replyCount + 1);
    }

    if (own) {
      // Not a failed one: the server refused it, so this echo isn't it.
      final i = messages.indexWhere((m) => m.isPending);
      if (i != -1) {
        _outbox.remove(_toChat);
        // The server's shape needs its poster; without one, keep ours.
        final sent = messages[i].videoNote;
        final echoed = message.videoNote;
        if (echoed != null && echoed.aspectRatio == null && sent?.aspectRatio != null) {
          message = message.copyWith(
            videoNote: VideoNote(
              duration: echoed.duration,
              videoUrl: echoed.videoUrl,
              posterUrl: echoed.posterUrl,
              aspectRatio: sent!.aspectRatio,
            ),
          );
        }
        state = state.copyWith(messages: [...messages]..[i] = message);
        return;
      }
    }
    state = state.copyWith(messages: [...messages, message]);
  }

  /// The server refused a message we sent. It answers sends in order, as the
  /// echo does, so it's the oldest one still pending. That bubble stays,
  /// marked as not sent with the server's reason, until [removeFailed].
  void _onSendError(String reason) {
    final target = _outbox.isEmpty ? _toChat : _outbox.removeAt(0);
    if (target == _toPosts) {
      state = state.copyWith(postUpload: null, postFailure: PostFailure(reason));
      return;
    }
    if (target != _toChat) return _onCommentRefused(target, reason);
    final messages = state.messages;
    final i = messages.indexWhere((m) => m.isPending);
    if (i == -1) {
      Log.warn('[ChatRoom] Send refused with nothing pending: $reason');
      return;
    }
    final failed = messages[i];
    final video = failed.videoNote;
    state = state.copyWith(
      messages: [...messages]
        ..[i] = failed.copyWith(
          sendError: reason,
          // Was waiting on the server's cut, which isn't coming.
          videoNote: video != null && video.processing
              ? VideoNote(duration: video.duration, aspectRatio: video.aspectRatio)
              : null,
        ),
    );
  }

  /// Takes a message the server refused off the screen. Nothing else can be
  /// removed this way.
  void removeFailed(String messageId) {
    bool failed(RoomMessage m) => m.id == messageId && m.sendError != null;
    List<RoomMessage> without(List<RoomMessage> list) => list.where((m) => !failed(m)).toList();
    final inChat = state.messages.any(failed);
    final inThreads = state.comments.values.any((t) => t.items.any(failed));
    if (!inChat && !inThreads) return;
    state = state.copyWith(
      messages: inChat ? without(state.messages) : null,
      comments: inThreads
          ? {
              for (final MapEntry(:key, :value) in state.comments.entries)
                key: value.copyWith(items: without(value.items), error: value.error),
            }
          : null,
    );
  }

  void _onIncomingPost(RoomMessage post, bool own) {
    if (state.posts.any((p) => p.id == post.id)) return;
    if (own) _outbox.remove(_toPosts);
    // Ours, and the bar is waiting on it (not still uploading another).
    final done = own && state.postUpload?.upload == null;
    state = state.copyWith(
      posts: [post, ...state.posts],
      postUpload: done ? null : state.postUpload,
    );
  }

  void _onIncomingComment(RoomMessage comment, String postId, bool own) {
    final thread = state.comments[postId];
    if (thread != null && thread.items.any((c) => c.id == comment.id)) return;
    if (own) _outbox.remove(postId);
    Map<String, CommentThread>? comments;
    if (thread != null) {
      final items = [...thread.items];
      final i = own ? items.indexWhere((c) => c.isPending) : -1;
      if (i != -1) {
        items[i] = comment;
      } else {
        items.add(comment);
      }
      comments = {...state.comments, postId: thread.copyWith(items: items, error: thread.error)};
    }
    RoomMessage bump(RoomMessage p) => p.copyWith(replyCount: p.replyCount + 1);
    state = state.copyWith(
      posts: _updated(state.posts, postId, bump),
      pins: _updated(state.pins, postId, bump),
      comments: comments,
    );
  }

  /// The server refused a comment on [postId]: the oldest one still pending
  /// there stays, marked as not sent.
  void _onCommentRefused(String postId, String reason) {
    final thread = state.comments[postId];
    final i = thread?.items.indexWhere((m) => m.isPending) ?? -1;
    if (thread == null || i == -1) {
      Log.warn('[ChatRoom] Comment refused with nothing pending: $reason');
      return;
    }
    final items = [...thread.items]..[i] = thread.items[i].copyWith(sendError: reason);
    _setThread(postId, thread.copyWith(items: items, error: thread.error));
  }

  void _onPresence(Json data) {
    if (data['id']?.toString() != args.roomId) return;
    final users = data['allUsers'];
    state = state.copyWith(onlineCount: users is List ? users.length : 0);
  }

  void _onSocketStatus() {
    state = state.copyWith(
      isConnected: _socket.connected,
      isJoined: _socket.joined,
      joinError: _socket.joinError,
      isAdmin: _socket.isAdmin,
    );
  }
}
