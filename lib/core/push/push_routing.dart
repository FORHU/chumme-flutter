import '../../app/router.dart';

/// `data.type` values the API sends (chumme-api `reply-push.service.ts`,
/// `device-token.controller.ts`).
abstract final class PushType {
  /// Someone replied to the user's message in a Circle chat.
  static const roomReply = 'room_reply';
  static const sportKickoff = 'sport_kickoff';

  /// The admin test endpoint. Opens nothing.
  static const test = 'test';
}

/// Where tapping a push opens, or null to just bring the app up.
String? pushLocation(Map<String, dynamic> data) {
  String? text(String key) {
    final value = data[key];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  switch (text('type')) {
    case PushType.sportKickoff:
      final eventId = text('eventId');
      return eventId == null ? null : Routes.matchRoomLocation(eventId);
    case PushType.roomReply:
      final roomId = text('roomId');
      if (roomId == null) return null;
      return Routes.chatRoomLocation(roomId: roomId, roomName: text('roomName') ?? '');
    default:
      return null;
  }
}

/// Whether [location] (the screen on top) is the chat this push is about, so
/// an alert for it would only repeat what the user is reading.
bool isPushForOpenChat(Map<String, dynamic> data, Uri location) =>
    (data['type'] == PushType.roomReply &&
        location.path == Routes.chatRoom &&
        location.queryParameters['roomId'] == data['roomId']) ||
    (data['type'] == PushType.sportKickoff &&
        location.path == Routes.matchRoom &&
        location.queryParameters['eventId'] == data['eventId']);
