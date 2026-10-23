import '../../../core/api/json.dart';
import '../../../core/logging/logger.dart';
import '../../community/data/community_socket.dart' show RoomSocket, SocketHandler;
import 'sport_message.dart';

/// Match-room event names. RN `services/socket/sports.socket.ts`; the server
/// side is chumme-api `events/sports/match-room.handlers.ts`. Namespaced
/// `sport_*`, so they share the Circles socket without crossing into it.
abstract final class MatchEvents {
  // Emitted
  static const join = 'sport_join';
  static const leave = 'sport_leave';

  /// Emitted to send, and received as the broadcast of every room message.
  static const message = 'sport_message';

  // Received
  static const joinSuccess = 'sport_join_success';
  static const messageFailed = 'sport_message_failed';
  static const connect = 'connect';
  static const disconnect = 'disconnect';
}

/// Socket lifecycle for one match room, in the order RN `useMatchRoom` and
/// [CommunityRoomSocket] use: listeners first, then `sport_join` on every
/// `connect` (and now, if already connected). A match room has no membership
/// or password: joining only subscribes to the fixture's broadcasts.
class MatchRoomSocket {
  MatchRoomSocket({
    required this.eventId,
    required this.onMessage,
    required this.onSendFailed,
    required this.onStatusChanged,
  });

  final String eventId;
  final void Function(SportMessage message) onMessage;
  final void Function(String reason) onSendFailed;

  /// Called whenever [connected] changes. Never called from [detach].
  final void Function() onStatusChanged;

  bool connected = false;

  RoomSocket? _socket;
  bool _active = true;
  bool _attached = false;

  late final Map<String, SocketHandler> _handlers = {
    MatchEvents.joinSuccess: _onJoinSuccess,
    MatchEvents.message: _onMessage,
    MatchEvents.messageFailed: _onMessageFailed,
    MatchEvents.connect: _onConnect,
    MatchEvents.disconnect: _onDisconnect,
  };

  Future<void> attach(Future<RoomSocket> Function() ensureSocket) async {
    if (!_active) return;
    final RoomSocket socket;
    try {
      socket = await ensureSocket();
    } catch (e, st) {
      Log.error('[MatchSocket] Setup failed', e, st);
      return;
    }
    if (!_active || _attached) return;
    _attached = true;
    _socket = socket;
    _setConnected(socket.connected);
    _handlers.forEach(socket.on);
    if (socket.connected) _join();
  }

  /// Safe to call more than once, and before [attach] finishes.
  void detach() {
    _active = false;
    _attached = false;
    final socket = _socket;
    _socket = null;
    connected = false;
    if (socket == null) return;
    socket.emit(MatchEvents.leave, {'eventId': eventId});
    _handlers.forEach(socket.off);
  }

  /// A voice note: the uploaded file's id, its [duration] in seconds and its
  /// [waveform]. The server checks [sportTeamId] is playing in this fixture.
  void sendVoice({
    required String sportTeamId,
    required String voiceMessageId,
    required int duration,
    required List<double> waveform,
  }) {
    _socket?.emit(MatchEvents.message, {
      'eventId': eventId,
      'sportTeamId': sportTeamId,
      'voiceMessageId': voiceMessageId,
      'duration': duration,
      'waveform': waveform,
    });
  }

  void _join() => _socket?.emit(MatchEvents.join, {'eventId': eventId});

  void _setConnected(bool value) {
    if (value == connected) return;
    connected = value;
    onStatusChanged();
  }

  void _onConnect(dynamic _) {
    if (!_active) return;
    _setConnected(true);
    _join();
  }

  void _onDisconnect(dynamic reason) {
    if (!_active) return;
    Log.info('[MatchSocket] Disconnected: $reason');
    _setConnected(false);
  }

  void _onJoinSuccess(dynamic data) {
    if (_active) Log.info('[MatchSocket] Joined match: ${_json(data)?['eventId']}');
  }

  void _onMessage(dynamic data) {
    if (!_active) return;
    final json = _json(data);
    // One socket carries every match room the app has open.
    if (json == null || json['sportEventId']?.toString() != eventId) return;
    onMessage(SportMessage.fromJson(json));
  }

  void _onMessageFailed(dynamic data) {
    if (!_active) return;
    final reason = _json(data)?['message']?.toString();
    Log.warn('[MatchSocket] Send failed: $reason');
    onSendFailed(reason ?? 'Message failed to send');
  }

  static Json? _json(dynamic data) => data is Map ? Map<String, dynamic>.from(data) : null;
}
