import '../../../core/api/json.dart';

/// Where Chumme's answer to one question is at. The server's `chumme_status`.
enum ChummeState {
  /// Answering. Sent to the whole room.
  thinking,

  /// Answered; the answer itself came as a normal comment. Whole room.
  done,

  /// Couldn't answer. Whole room, so everyone's "thinking…" clears.
  failed,

  /// The asker asked too often. Only they get this.
  limited,

  /// A Community Admin turned Chumme off in this room. Only the asker.
  disabled;

  static ChummeState? parse(Object? value) => switch (value) {
    'thinking' => thinking,
    'done' => done,
    'failed' => failed,
    'limited' => limited,
    'disabled' => disabled,
    _ => null,
  };
}

/// One `chumme_status` event: Chumme's progress on [questionMessageId], whose
/// answer goes under the post [postId].
class ChummeStatus {
  const ChummeStatus({required this.questionMessageId, required this.postId, required this.state});

  final String questionMessageId;
  final String postId;
  final ChummeState state;

  static ChummeStatus? fromJson(Json json) {
    final question = json['questionMessageId']?.toString();
    final post = json['postId']?.toString();
    final state = ChummeState.parse(json['state']);
    if (question == null || post == null || state == null) return null;
    return ChummeStatus(questionMessageId: question, postId: post, state: state);
  }

  /// What the person who asked is told when Chumme won't answer, if anything.
  String? get notice => switch (state) {
    ChummeState.failed => "Chumme couldn't answer that. Try again in a bit.",
    ChummeState.limited => "You've asked Chumme a lot. Give it a few minutes.",
    ChummeState.disabled => 'Chumme is turned off in this room.',
    _ => null,
  };
}

/// Chumme in one room, from `join_room_success` or
/// `GET /room-messages/:roomId/assistant`.
class ChummeRoomSettings {
  const ChummeRoomSettings({
    required this.enabled,
    this.canEdit = false,
    this.note,
    this.userId,
    this.username = 'chumme',
  });

  /// What a server without Chumme's settings means: it answers everywhere.
  static const fallback = ChummeRoomSettings(enabled: true);

  static ChummeRoomSettings? fromJson(Object? json) {
    if (json is! Map) return null;
    final username = json['username']?.toString();
    return ChummeRoomSettings(
      enabled: json['enabled'] != false,
      canEdit: json['canEdit'] == true,
      note: json['note']?.toString(),
      userId: json['userId']?.toString(),
      username: username == null || username.isEmpty ? 'chumme' : username,
    );
  }

  /// Whether `@chumme` gets an answer here.
  final bool enabled;

  /// The user is this room's Community Admin, who may turn Chumme on or off.
  final bool canEdit;

  /// The admin's note that sets Chumme's tone here. Only sent to the admin.
  final String? note;

  /// The account Chumme's answers come from.
  final String? userId;

  /// What to type after `@` to ask it.
  final String username;

  /// `@chumme`, ready to put in the comment box.
  String get mention => '@$username';
}
