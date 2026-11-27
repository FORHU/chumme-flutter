import 'dart:async';
import 'dart:io';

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

class ChatRoomState {
  const ChatRoomState({
    this.messages = const [],
    this.isLoadingHistory = true,
    this.historyError,
    this.isConnected = false,
    this.isJoined = false,
    this.joinError,
    this.onlineCount = 0,
    this.replyingTo,
    this.videoUpload,
  });

  /// Oldest first.
  final List<RoomMessage> messages;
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
  }) => ChatRoomState(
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
    ref.onDispose(() => _videoCancel?.cancel());
    final socket = CommunityRoomSocket(
      roomId: args.roomId,
      roomName: args.roomName,
      onMessage: _onIncoming,
      onPresence: _onPresence,
      onStatusChanged: _onSocketStatus,
      onReactions: _onReactions,
      onSendError: _onSendError,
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
      fresh = await ref.read(communityRepositoryProvider).roomMessages(args.roomId);
    } on ApiException catch (e) {
      Log.warn('[ChatRoom] Could not refresh media links: ${e.message}');
      return;
    }
    if (!ref.mounted) return;
    _linksFetchedAt = startedAt;
    final byId = {for (final m in fresh) m.id: m};
    var changed = false;
    final messages = [
      for (final m in state.messages)
        if (byId[m.id] case final f?) _withLinksFrom(m, f, () => changed = true) else m,
    ];
    if (changed) state = state.copyWith(messages: messages);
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
    if (newVideo == null && newVoice == null) return m;
    onChange();
    return m.copyWith(videoNote: newVideo, voiceNote: newVoice);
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

  RoomMessage? _find(String id) => state.messages.where((m) => m.id == id).firstOrNull;

  void _setReactions(String messageId, List<MessageReaction> reactions) {
    final i = state.messages.indexWhere((m) => m.id == messageId);
    if (i == -1) return;
    state = state.copyWith(
      messages: [...state.messages]..[i] = state.messages[i].copyWith(reactions: reactions),
    );
  }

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
    state = state.copyWith(
      messages: state.messages.where((m) => m.id != message.id).toList(),
      replyingTo: replyingTo?.id == message.id ? null : replyingTo,
    );
    ref.read(pinnedMessagesProvider.notifier).unpin(args.roomId, message.id);
  }

  /// The text RN puts on a voice message, which the server stores as content.
  static const _voiceContent = 'Voice Message';
  static const _voiceContentType = 'audio/mp4';
  static const _videoContent = 'Video Message';

  Future<void> _loadHistory() async {
    state = state.copyWith(isLoadingHistory: true, historyError: null);
    try {
      final repo = ref.read(communityRepositoryProvider);
      await repo.joinRoom(args.roomId);
      final fetchedAt = clock.now();
      final history = await repo.roomMessages(args.roomId);
      if (!ref.mounted) return;
      _linksFetchedAt = fetchedAt;
      // On a retry the socket is already live; keep what it delivered meanwhile.
      final ids = {for (final m in history) m.id};
      final live = state.messages.where((m) => !ids.contains(m.id));
      state = state.copyWith(messages: [...history, ...live], isLoadingHistory: false);
    } on ApiException catch (e) {
      Log.warn('[ChatRoom] Failed to load history: ${e.message}');
      if (!ref.mounted) return;
      state = state.copyWith(isLoadingHistory: false, historyError: errorMessage(e));
    }
  }

  /// RN `handleIncomingMessage`. The server echoes our own messages back; the
  /// echo replaces the oldest optimistic bubble. Changes from RN:
  /// - A message whose id is already in the list is dropped, not duplicated.
  /// - Our own message with no optimistic bubble (sent from another device)
  ///   is shown. RN dropped it.
  /// - A reply bumps its parent's reply count. History files replies under
  ///   their thread, so without this "N replies" is behind until a reload.
  void _onIncoming(RoomMessage incoming) {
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

    final me = ref.read(currentUserProvider)?.id;
    if (me != null && message.isFrom(me)) {
      // Not a failed one: the server refused it, so this echo isn't it.
      final i = messages.indexWhere((m) => m.isPending);
      if (i != -1) {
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
    final messages = state.messages;
    if (!messages.any((m) => m.id == messageId && m.sendError != null)) return;
    state = state.copyWith(
      messages: messages.where((m) => m.id != messageId).toList(),
    );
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
    );
  }
}
