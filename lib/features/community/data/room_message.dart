import '../../../core/api/avatar_url.dart';
import '../../../core/api/json.dart';
import '../../../core/auth/app_user.dart';
import 'klipy_item.dart';

/// Who wrote a message. RN `FeedUser` in `types/api.types.ts`.
class MessageAuthor {
  const MessageAuthor({required this.id, this.username = '', this.name, this.avatarUrl});

  factory MessageAuthor.fromJson(Json json) => MessageAuthor(
    id: json['id']?.toString() ?? '',
    username: json['username'] as String? ?? '',
    name: json['name'] as String?,
    avatarUrl: avatarUrlFrom(json),
  );

  factory MessageAuthor.fromUser(AppUser user) => MessageAuthor(
    id: user.id,
    username: user.username,
    name: user.name,
    avatarUrl: user.avatarUrl,
  );

  final String id;
  final String username;
  final String? name;
  final String? avatarUrl;

  /// RN ChatMessageBubble: `username || name || 'User'`.
  String get displayName {
    if (username.isNotEmpty) return username;
    final n = name;
    return n != null && n.isNotEmpty ? n : 'User';
  }
}

/// An uploaded video attached to a message.
class VideoNote {
  const VideoNote({
    required this.duration,
    this.videoUrl,
    this.posterUrl,
    this.aspectRatio,
    this.processing = false,
  });

  /// Seconds.
  final double duration;

  /// Null while [processing], and on a video that failed to send.
  final String? videoUrl;

  /// Ours, sent over the length limit: the server is cutting it down. There's
  /// nothing to play until its echo brings the cut; the upload is the whole
  /// clip, so playing that would show what the room never gets.
  final bool processing;

  /// A still the server took from the video, shown until it plays. Null on
  /// videos sent before posters existed, and while ours is still sending.
  final String? posterUrl;

  /// Width over height, the right way up. Null when the server didn't say.
  final double? aspectRatio;

  /// Takes the frontend shape (`videoNote`) or the raw DB shape
  /// (`videoMessage: { fileUrl, metaData: { duration, posterUrl, width, height } }`),
  /// mirroring [VoiceNote.fromMessageJson].
  static VideoNote? fromMessageJson(Json json) {
    final note = json['videoNote'];
    if (note is Map) {
      return VideoNote(
        duration: VoiceNote._number(note['duration']),
        videoUrl: note['videoUrl'] as String?,
        posterUrl: _nonEmpty(note['posterUrl']),
        aspectRatio: _ratio(note['width'], note['height']),
      );
    }
    final raw = json['videoMessage'];
    if (raw is Map) {
      final meta = raw['metaData'] is Map ? raw['metaData'] as Map : const {};
      return VideoNote(
        duration: VoiceNote._number(meta['duration']),
        videoUrl: raw['fileUrl'] as String?,
        posterUrl: _nonEmpty(meta['posterUrl']),
        aspectRatio: _ratio(meta['width'], meta['height']),
      );
    }
    return null;
  }

  static String? _nonEmpty(Object? value) => value is String && value.isNotEmpty ? value : null;

  static double? _ratio(Object? width, Object? height) =>
      width is num && height is num && width > 0 && height > 0 ? width / height : null;
}

/// A voice note attached to a message.
class VoiceNote {
  const VoiceNote({
    required this.duration,
    this.waveform = const [],
    this.audioUrl,
    this.isSynthetic = false,
  });

  /// Seconds.
  final double duration;
  final List<double> waveform;
  final String? audioUrl;
  final bool isSynthetic;

  /// Takes the frontend shape (`voiceNote`) or the raw DB shape
  /// (`voiceMessage: { fileUrl, metaData: { duration, waveform } }`), like RN
  /// `getRoomMessages` and the socket handler in `chat-room.tsx`.
  static VoiceNote? fromMessageJson(Json json) {
    final note = json['voiceNote'];
    if (note is Map) {
      return VoiceNote(
        duration: _number(note['duration']),
        waveform: _waveform(note['waveform']),
        audioUrl: note['audioUrl'] as String?,
        isSynthetic: note['isSynthetic'] == true || _isSynthetic(json['voiceMessage']),
      );
    }
    final raw = json['voiceMessage'];
    if (raw is Map) {
      final meta = raw['metaData'] is Map ? raw['metaData'] as Map : const {};
      return VoiceNote(
        duration: _number(meta['duration']),
        waveform: _waveform(meta['waveform']),
        audioUrl: raw['fileUrl'] as String?,
        isSynthetic: _isSynthetic(raw),
      );
    }
    return null;
  }

  static double _number(Object? value) => value is num ? value.toDouble() : 0;

  static bool _isSynthetic(Object? raw) {
    if (raw is! Map) return false;
    final meta = raw['metaData'];
    if (meta is! Map) return false;
    final provenance = meta['syntheticVoice'];
    return provenance is Map && provenance['version'] == 1;
  }

  static List<double> _waveform(Object? value) =>
      value is List ? value.whereType<num>().map((n) => n.toDouble()).toList() : const [];
}

/// One emoji on a message: how many people left it, and who.
class MessageReaction {
  const MessageReaction({required this.emoji, required this.userIds});

  final String emoji;
  final List<String> userIds;

  int get count => userIds.length;

  bool by(String userId) => userIds.contains(userId);

  /// Reads both server shapes, keeping the order emojis first appeared in:
  /// - socket `message_reaction_updated`: `[{emoji, count, userIds}]`
  /// - REST history: one row per reaction, `[{emoji, userId, user}]`
  static List<MessageReaction> listFromJson(Object? value) {
    if (value is! List) return const [];
    final byEmoji = <String, List<String>>{};
    for (final item in value.whereType<Map<Object?, Object?>>()) {
      final emoji = item['emoji'];
      if (emoji is! String || emoji.isEmpty) continue;
      final users = byEmoji.putIfAbsent(emoji, () => []);
      final ids = item['userIds'];
      final user = item['user'];
      final single = item['userId'] ?? (user is Map ? user['id'] : null);
      for (final id in [if (ids is List) ...ids, ?single]) {
        final s = id.toString();
        if (!users.contains(s)) users.add(s);
      }
    }
    return [
      for (final MapEntry(:key, :value) in byEmoji.entries)
        if (value.isNotEmpty) MessageReaction(emoji: key, userIds: List.unmodifiable(value)),
    ];
  }

  /// [reactions] with [userId]'s [emoji] added, or removed if it was there.
  /// What the server will do, applied ahead of its answer.
  static List<MessageReaction> toggled(
    List<MessageReaction> reactions,
    String emoji,
    String userId,
  ) {
    final i = reactions.indexWhere((r) => r.emoji == emoji);
    if (i == -1) {
      return [
        ...reactions,
        MessageReaction(emoji: emoji, userIds: [userId]),
      ];
    }
    final r = reactions[i];
    final users = r.by(userId)
        ? r.userIds.where((id) => id != userId).toList()
        : [...r.userIds, userId];
    return [
      for (var j = 0; j < reactions.length; j++)
        if (j != i)
          reactions[j]
        else if (users.isNotEmpty)
          MessageReaction(emoji: emoji, userIds: users),
    ];
  }
}

/// A post's photo. The server sends `imageNote` with a signed link on both
/// history and broadcasts.
class ImageNote {
  const ImageNote({this.imageUrl, this.aspectRatio});

  final String? imageUrl;

  /// Width over height, when the poster's phone reported the size.
  final double? aspectRatio;

  static ImageNote? fromMessageJson(Json json) {
    final note = json['imageNote'];
    if (note is Map) {
      return ImageNote(
        imageUrl: note['imageUrl'] as String?,
        aspectRatio: _ratio(note['width'], note['height']),
      );
    }
    // History without the signed note: the raw file row.
    final raw = json['imageMessage'];
    if (raw is Map) {
      final meta = raw['metaData'] is Map ? raw['metaData'] as Map : const {};
      return ImageNote(
        imageUrl: raw['fileUrl'] as String?,
        aspectRatio: _ratio(meta['width'], meta['height']),
      );
    }
    return null;
  }

  static double? _ratio(Object? w, Object? h) =>
      w is num && h is num && w > 0 && h > 0 ? w / h : null;
}

/// One chat message in a Circle room. RN `Message` in `types/api.types.ts`.
///
/// The same parser reads REST history and socket broadcasts. A broadcast is
/// the REST shape plus `room_id`, with the author sometimes under `sender`
/// and the id sometimes numeric (RN `RoomMessagePayload`).
class RoomMessage {
  const RoomMessage({
    required this.id,
    required this.content,
    required this.createdAt,
    this.authorId,
    this.author,
    this.parentMessageId,
    this.parentMessage,
    this.replyCount = 0,
    this.voiceNote,
    this.videoNote,
    this.attachment,
    this.reactions = const [],
    this.isOptimistic = false,
    this.sendError,
    this.imageNote,
    this.pinnedAt,
    this.isAssistant = false,
  });

  factory RoomMessage.fromJson(Json json) {
    final authorJson = [json['author'], json['user'], json['sender']].whereType<Json>().firstOrNull;
    final author = authorJson == null ? null : MessageAuthor.fromJson(authorJson);
    final parent = json['parentMessage'];
    final count = json['_count'];
    final content = json['content'];
    return RoomMessage(
      // RN falls back to a random id for a broadcast without one.
      id: json['id']?.toString() ?? _localId(),
      content: content is String ? content : '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      authorId: (json['authorId'] ?? json['userId'])?.toString() ?? author?.id,
      author: author,
      parentMessageId: json['parentMessageId']?.toString(),
      parentMessage: parent is Json ? RoomMessage.fromJson(parent) : null,
      replyCount: count is Map && count['replies'] is num ? (count['replies'] as num).toInt() : 0,
      voiceNote: VoiceNote.fromMessageJson(json),
      videoNote: VideoNote.fromMessageJson(json),
      attachment: KlipyItem.fromAttachment(json['attachment']),
      reactions: MessageReaction.listFromJson(json['reactions']),
      imageNote: ImageNote.fromMessageJson(json),
      pinnedAt: DateTime.tryParse(json['pinnedAt'] as String? ?? '')?.toLocal(),
      // `isAssistant` from servers with Chumme's own account; `isChumme` /
      // `isSystem` from older ones, which saved its answers under the asker.
      isAssistant:
          json['isAssistant'] == true || json['isChumme'] == true || json['isSystem'] == true,
    );
  }

  /// The local bubble shown the moment a message is sent. Replaced by the
  /// server's broadcast of the same message (see `ChatRoomController`).
  factory RoomMessage.optimistic({
    required String content,
    AppUser? me,
    RoomMessage? parent,
    VoiceNote? voiceNote,
    VideoNote? videoNote,
    KlipyItem? attachment,
  }) => RoomMessage(
    id: _localId(),
    content: content,
    createdAt: DateTime.now(),
    authorId: me?.id,
    author: me == null ? null : MessageAuthor.fromUser(me),
    parentMessageId: parent?.id,
    parentMessage: parent,
    voiceNote: voiceNote,
    videoNote: videoNote,
    attachment: attachment,
    isOptimistic: true,
  );

  final String id;
  final String content;
  final DateTime createdAt;
  final String? authorId;
  final MessageAuthor? author;
  final String? parentMessageId;
  final RoomMessage? parentMessage;
  final int replyCount;
  final VoiceNote? voiceNote;
  final VideoNote? videoNote;

  /// A GIF or sticker from KLIPY. [content] is then just "GIF" / "Sticker".
  final KlipyItem? attachment;

  /// In the order each emoji was first used.
  final List<MessageReaction> reactions;

  /// Sent from this device and not yet echoed back by the server.
  final bool isOptimistic;

  /// Why the server refused this optimistic message. It stays on screen,
  /// marked as not sent, until removed; no echo will replace it.
  final String? sendError;

  /// A post's photo. Every top-level message is a post in the room's feed;
  /// its replies are its comments.
  final ImageNote? imageNote;

  /// When a Community Admin pinned it to the top of the room, if they did.
  final DateTime? pinnedAt;

  /// Written by Chumme, the room's AI assistant, in answer to an `@chumme`.
  /// Shown with Chumme's mark and an AI badge, never as a member's comment.
  final bool isAssistant;

  /// Optimistic and still waiting for its echo.
  bool get isPending => isOptimistic && sendError == null;

  /// RN `isOwnMessage` in ChatMessageList.
  bool isFrom(String userId) => authorId == userId || author?.id == userId;

  /// Messages from one sender within this gap read as a single run.
  static const groupGap = Duration(minutes: 5);

  /// Whether this message carries on [previous]'s run: same sender, close in
  /// time. Only the first message of a run shows the sender's photo and name.
  bool continues(RoomMessage? previous) {
    if (previous == null) return false;
    final sender = authorId ?? author?.id;
    final before = previous.authorId ?? previous.author?.id;
    if (sender == null || sender.isEmpty || sender != before) return false;
    return createdAt.difference(previous.createdAt).abs() <= groupGap;
  }

  /// One-line text for quotes and previews.
  String get preview => attachment != null
      ? attachment!.kind.label
      : content.isNotEmpty
      ? content
      : imageNote != null
      ? 'Photo'
      : videoNote != null
      ? 'Video message'
      : voiceNote != null
      ? 'Voice message'
      : '';

  /// Only a message the server has seen can be replied to, pinned or
  /// translated: the server doesn't know an optimistic bubble's local id.
  bool get isLocal => isOptimistic || id.startsWith('local-');

  static const _keep = Object();

  RoomMessage copyWith({
    Object? parentMessage = _keep,
    int? replyCount,
    List<MessageReaction>? reactions,
    VoiceNote? voiceNote,
    VideoNote? videoNote,
    ImageNote? imageNote,
    String? sendError,
  }) => RoomMessage(
    id: id,
    content: content,
    createdAt: createdAt,
    authorId: authorId,
    author: author,
    parentMessageId: parentMessageId,
    parentMessage: identical(parentMessage, _keep)
        ? this.parentMessage
        : parentMessage as RoomMessage?,
    replyCount: replyCount ?? this.replyCount,
    voiceNote: voiceNote ?? this.voiceNote,
    videoNote: videoNote ?? this.videoNote,
    attachment: attachment,
    reactions: reactions ?? this.reactions,
    isOptimistic: isOptimistic,
    sendError: sendError ?? this.sendError,
    imageNote: imageNote ?? this.imageNote,
    pinnedAt: pinnedAt,
    isAssistant: isAssistant,
  );

  static int _seq = 0;
  static String _localId() => 'local-${DateTime.now().microsecondsSinceEpoch}-${_seq++}';
}
