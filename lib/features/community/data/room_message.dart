import '../../../core/api/json.dart';
import '../../../core/auth/app_user.dart';

/// Who wrote a message. RN `FeedUser` in `types/api.types.ts`.
class MessageAuthor {
  const MessageAuthor({required this.id, this.username = '', this.name, this.avatarUrl});

  factory MessageAuthor.fromJson(Json json) => MessageAuthor(
    id: json['id']?.toString() ?? '',
    username: json['username'] as String? ?? '',
    name: json['name'] as String?,
    avatarUrl: _avatarUrl(json),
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

  /// `avatar` is a URL string or `{ fileUrl }`; older payloads send a flat
  /// `avatarUrl`.
  static String? _avatarUrl(Json json) {
    final avatar = json['avatar'];
    if (avatar is String && avatar.isNotEmpty) return avatar;
    if (avatar is Map) {
      final url = avatar['fileUrl'] ?? avatar['url'];
      if (url is String && url.isNotEmpty) return url;
    }
    return json['avatarUrl'] as String?;
  }
}

/// A voice note attached to a message.
class VoiceNote {
  const VoiceNote({required this.duration, this.waveform = const [], this.audioUrl});

  /// Seconds.
  final double duration;
  final List<double> waveform;
  final String? audioUrl;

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
      );
    }
    final raw = json['voiceMessage'];
    if (raw is Map) {
      final meta = raw['metaData'] is Map ? raw['metaData'] as Map : const {};
      return VoiceNote(
        duration: _number(meta['duration']),
        waveform: _waveform(meta['waveform']),
        audioUrl: raw['fileUrl'] as String?,
      );
    }
    return null;
  }

  static double _number(Object? value) => value is num ? value.toDouble() : 0;

  static List<double> _waveform(Object? value) =>
      value is List ? value.whereType<num>().map((n) => n.toDouble()).toList() : const [];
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
    this.isOptimistic = false,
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
    );
  }

  /// The local bubble shown the moment a message is sent. Replaced by the
  /// server's broadcast of the same message (see `ChatRoomController`).
  factory RoomMessage.optimistic({required String content, AppUser? me, RoomMessage? parent}) =>
      RoomMessage(
        id: _localId(),
        content: content,
        createdAt: DateTime.now(),
        authorId: me?.id,
        author: me == null ? null : MessageAuthor.fromUser(me),
        parentMessageId: parent?.id,
        parentMessage: parent,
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

  /// Sent from this device and not yet echoed back by the server.
  final bool isOptimistic;

  /// RN `isOwnMessage` in ChatMessageList.
  bool isFrom(String userId) => authorId == userId || author?.id == userId;

  /// One-line text for quotes and previews.
  String get preview => content.isNotEmpty ? content : (voiceNote != null ? 'Voice message' : '');

  /// Only a message the server has seen can be replied to, pinned or
  /// translated: the server doesn't know an optimistic bubble's local id.
  bool get isLocal => isOptimistic || id.startsWith('local-');

  static const _keep = Object();

  RoomMessage copyWith({Object? parentMessage = _keep, int? replyCount}) => RoomMessage(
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
    voiceNote: voiceNote,
    isOptimistic: isOptimistic,
  );

  static int _seq = 0;
  static String _localId() => 'local-${DateTime.now().microsecondsSinceEpoch}-${_seq++}';
}
