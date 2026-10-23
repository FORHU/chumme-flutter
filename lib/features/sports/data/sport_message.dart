import '../../../core/api/json.dart';
import '../../community/data/room_message.dart' show VoiceNote;

/// One message in a match room. RN `SportMessage` in `sports.service.ts`; the
/// REST history and the `sport_message` broadcast send the same row.
class SportMessage {
  const SportMessage({
    required this.id,
    required this.sportEventId,
    required this.createdAt,
    this.sportTeamId,
    this.isSystem = false,
    this.content,
    this.author,
    this.voiceNote,
  });

  factory SportMessage.fromJson(Json json) {
    final author = json['author'];
    return SportMessage(
      id: json['id']?.toString() ?? '',
      sportEventId: json['sportEventId']?.toString() ?? '',
      sportTeamId: json['sportTeamId']?.toString(),
      isSystem: json['isSystem'] == true,
      content: json['content'] as String?,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toLocal() ?? DateTime(0),
      author: author is Map ? SportMessageAuthor.fromJson(unwrapObject(author)) : null,
      voiceNote: VoiceNote.fromMessageJson(json),
    );
  }

  final String id;
  final String sportEventId;

  /// The side it was sent for. Null on the sports bot's messages ("Kick off",
  /// "GOAL — 1-0"), which belong to neither column.
  final String? sportTeamId;
  final bool isSystem;
  final String? content;
  final DateTime createdAt;
  final SportMessageAuthor? author;
  final VoiceNote? voiceNote;

  bool get isVoice => voiceNote?.audioUrl?.isNotEmpty ?? false;
}

class SportMessageAuthor {
  const SportMessageAuthor({required this.id, this.username, this.name, this.avatarUrl});

  factory SportMessageAuthor.fromJson(Json json) {
    final avatar = json['avatar'];
    return SportMessageAuthor(
      id: json['id']?.toString() ?? '',
      username: json['username'] as String?,
      name: json['name'] as String?,
      avatarUrl: avatar is Map ? avatar['fileUrl'] as String? : null,
    );
  }

  final String id;
  final String? username;
  final String? name;
  final String? avatarUrl;

  /// What a match room labels a message with, as RN.
  String get displayName {
    for (final n in [username, name]) {
      if (n != null && n.isNotEmpty) return n;
    }
    return 'Fan';
  }
}

/// A page of history, newest first. [nextCursor] is the oldest message's id,
/// passed back as `before` for the page behind it.
typedef SportMessagePage = ({List<SportMessage> items, bool hasMore, String? nextCursor});
