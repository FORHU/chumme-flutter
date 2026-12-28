import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../core/api/json.dart';
import '../../../core/logging/logger.dart';
import '../../../core/socket/socket_service.dart';
import 'chumme_assistant.dart';
import 'room_message.dart';

typedef SocketHandler = void Function(dynamic data);

/// The part of a socket.io socket a chat room uses. Lets tests drive
/// [CommunityRoomSocket] without a server.
abstract interface class RoomSocket {
  bool get connected;
  void on(String event, SocketHandler handler);
  void off(String event, SocketHandler handler);
  void emit(String event, Object? data);

  /// Emits [event] and calls [ack] with the server's reply to it.
  void emitWithAck(String event, Object? data, void Function(dynamic response) ack);
}

class IoRoomSocket implements RoomSocket {
  IoRoomSocket(this._socket);

  final io.Socket _socket;

  @override
  bool get connected => _socket.connected;

  @override
  void on(String event, SocketHandler handler) => _socket.on(event, handler);

  @override
  void off(String event, SocketHandler handler) => _socket.off(event, handler);

  @override
  void emit(String event, Object? data) => _socket.emit(event, data);

  @override
  void emitWithAck(String event, Object? data, void Function(dynamic response) ack) =>
      _socket.emitWithAck(event, data, ack: ack);
}

/// The shared socket, wrapped. Returns without waiting for the handshake; see
/// [SocketService.ensureSocket].
final ensureRoomSocketProvider = Provider<Future<RoomSocket> Function()>((ref) {
  final service = ref.watch(socketServiceProvider);
  return () async => IoRoomSocket(await service.ensureSocket());
});

/// Circle chat event names. RN `services/socket/community.socket.ts`; the
/// server side is chumme-api `room.handlers.ts`.
abstract final class CommunityEvents {
  // Emitted
  static const joinRoom = 'join_room';
  static const leaveRoom = 'leave_room';

  /// Emitted to send, and received as the broadcast of every room message.
  static const sendMessageToRoom = 'send_message_to_room';

  /// `{room_id, messageId, emoji}`, acked with `{ok, reactions | message}`.
  static const toggleMessageReaction = 'toggle_message_reaction';

  /// `{room_id, messageId, pinned}`, Community Admins only, acked with
  /// `{ok, pins | message}`.
  static const setMessagePinned = 'set_message_pinned';

  // Received
  /// `{room_id, pins: [message]}`, newest pin first, to the whole room after
  /// any pin or unpin.
  static const roomPinsUpdated = 'room_pins_updated';

  /// `{room_id, messageId, reactions: [{emoji, count, userIds}]}`, to the
  /// whole room after anyone's toggle.
  static const messageReactionUpdated = 'message_reaction_updated';
  static const joinRoomSuccess = 'join_room_success';
  static const joinRoomFailed = 'join_room_failed';
  static const notAllowed = 'not_allowed';

  /// `{message}`: the server couldn't take a `send_message_to_room` (no room
  /// membership, a video it couldn't cut down, ...). Also used for a failed
  /// `@chumme` reply, which isn't about anything this device sent.
  static const error = 'error';
  static const circlePresenceUpdate = 'circle_presence_update';

  /// `{room_id, questionMessageId, postId, state}`: how Chumme's answer to an
  /// `@chumme` is going. See [ChummeState].
  static const chummeStatus = 'chumme_status';
  static const connect = 'connect';
  static const disconnect = 'disconnect';

  // Someone changed the Circles; listeners just refetch.
  static const categoryCreated = 'category_created';
  static const categoryUpdated = 'category_updated';
  static const categoryDeleted = 'category_deleted';
  static const subcategoryCreated = 'subcategory_created';
  static const subcategoryUpdated = 'subcategory_updated';
  static const subcategoryDeleted = 'subcategory_deleted';
}

/// Socket lifecycle for one Circle chat room. Port of RN
/// `modules/community/hooks/useCommunitySocket.ts`, in the same order:
///
/// 1. Get the socket without blocking on the handshake.
/// 2. Register ALL room listeners before emitting `join_room`.
/// 3. Emit `join_room` on every `connect`, so a reconnect rejoins.
/// 4. If already connected, `connect` won't fire again, so join now.
/// 5. [detach]: emit `leave_room`, then remove the listeners.
///
/// Unlike RN, [detach] removes only this room's handlers, never every handler
/// for an event: the socket is shared with other screens.
class CommunityRoomSocket {
  CommunityRoomSocket({
    required this.roomId,
    required this.roomName,
    required this.onMessage,
    required this.onPresence,
    required this.onStatusChanged,
    this.onReactions,
    this.onSendError,
    this.onPins,
    this.onChummeStatus,
  });

  /// The room's pins changed: the full list, newest pin first.
  final void Function(List<RoomMessage> pins)? onPins;

  /// Chumme started, finished or gave up on answering an `@chumme`.
  final void Function(ChummeStatus status)? onChummeStatus;

  /// Chumme in this room, from `join_room_success`. [ChummeRoomSettings.fallback]
  /// until then, and from servers that don't send it.
  ChummeRoomSettings assistant = ChummeRoomSettings.fallback;

  /// The server counts this user as the room's Community Admin (it owns the
  /// room or its Circle): they may post, upload video and pin. From
  /// `join_room_success`; false until then.
  bool isAdmin = false;

  final String roomId;
  final String roomName;
  final void Function(RoomMessage message) onMessage;
  final void Function(Json data) onPresence;

  /// A message's reactions changed: the full list, as the server has it.
  final void Function(String messageId, List<MessageReaction> reactions)? onReactions;

  /// The server refused a message this device sent, with its reason. The
  /// server doesn't say which one; sends are answered in order.
  final void Function(String reason)? onSendError;

  /// The server's `error` for a failed `@chumme` reply. The message that
  /// mentioned it was sent fine, so this mustn't fail a pending one.
  static const _chummeReplyError = 'Chumme failed to respond';

  /// Called whenever [connected] or [joined] changes. Never called from
  /// [detach].
  final void Function() onStatusChanged;

  bool connected = false;

  /// The server acked `join_room` on the current connection. Sending is only
  /// safe while this is true: an emit made offline is flushed on reconnect
  /// before the rejoin is acked, and the server drops it.
  bool joined = false;

  /// Why the server refused the last `join_room` (`join_room_failed` or
  /// `not_allowed`), until the next attempt.
  String? joinError;

  RoomSocket? _socket;
  bool _active = true;

  /// RN `hasJoinedRef`: one attach per instance.
  bool _attached = false;

  /// Registered in this order, connect / disconnect last, as in RN. Stored
  /// once so [detach] passes `off` the same functions `on` got.
  late final Map<String, SocketHandler> _handlers = {
    CommunityEvents.joinRoomSuccess: _onJoinSuccess,
    CommunityEvents.joinRoomFailed: _onJoinFailed,
    CommunityEvents.notAllowed: _onNotAllowed,
    CommunityEvents.error: _onError,
    CommunityEvents.sendMessageToRoom: _onRoomMessage,
    CommunityEvents.messageReactionUpdated: _onReactionUpdated,
    CommunityEvents.roomPinsUpdated: _onPinsUpdated,
    CommunityEvents.chummeStatus: _onChummeStatus,
    CommunityEvents.circlePresenceUpdate: _onPresence,
    CommunityEvents.connect: _onConnect,
    CommunityEvents.disconnect: _onDisconnect,
  };

  Future<void> attach(Future<RoomSocket> Function() ensureSocket) async {
    if (!_active) return;
    final RoomSocket socket;
    try {
      // Step 1. Not `connect()`: a timed-out first handshake must not leave
      // the room without listeners while socket.io keeps retrying.
      socket = await ensureSocket();
    } catch (e, st) {
      Log.error('[CommunitySocket] Setup failed', e, st);
      return;
    }
    if (!_active || _attached) return;
    _attached = true;
    _socket = socket;
    _setStatus(connected: socket.connected);

    // Steps 2 and 3: room listeners, then connect / disconnect.
    _handlers.forEach(socket.on);

    // Step 4
    if (socket.connected) {
      Log.debug('[CommunitySocket] Emitting join_room for: $roomId');
      _join();
    } else {
      Log.debug('[CommunitySocket] Waiting for connect to join: $roomId');
    }
  }

  /// Step 5. Safe to call more than once, and before [attach] finishes.
  void detach() {
    _active = false;
    _attached = false;
    final socket = _socket;
    _socket = null;
    connected = false;
    joined = false;
    joinError = null;
    if (socket == null) return;
    socket.emit(CommunityEvents.leaveRoom, {'room_id': roomId, 'roomName': roomName});
    _handlers.forEach(socket.off);
  }

  /// A voice note is a message whose [voiceMessageId] is the uploaded file's
  /// id, with its [duration] (seconds) and [waveform] alongside. A video note
  /// uses [videoMessageId] the same way.
  void sendMessage({
    required String message,
    String? parentMessageId,
    String? voiceMessageId,
    String? videoMessageId,
    int? duration,
    List<double>? waveform,
    Json? attachment,
    String? imageMessageId,
    int? imageWidth,
    int? imageHeight,
  }) {
    _socket?.emit(CommunityEvents.sendMessageToRoom, {
      'room_id': roomId,
      'message': message,
      'roomName': roomName,
      'voiceMessageId': ?voiceMessageId,
      'videoMessageId': ?videoMessageId,
      'parentMessageId': ?parentMessageId,
      'duration': ?duration,
      'waveform': ?waveform,
      'attachment': ?attachment,
      'imageMessageId': ?imageMessageId,
      'imageWidth': ?imageWidth,
      'imageHeight': ?imageHeight,
    });
  }

  /// Pins or unpins [messageId] for the whole room. [onRefused] gets the
  /// server's reason if it said no. Returns false, sending nothing, if there's
  /// no socket.
  bool setPinned({
    required String messageId,
    required bool pinned,
    void Function(String reason)? onRefused,
  }) {
    final socket = _socket;
    if (socket == null) return false;
    socket.emitWithAck(
      CommunityEvents.setMessagePinned,
      {'room_id': roomId, 'messageId': messageId, 'pinned': pinned},
      (response) {
        if (!_active) return;
        final json = _json(response is List && response.isNotEmpty ? response.first : response);
        if (json == null || json['ok'] == true) return;
        onRefused?.call(json['message']?.toString() ?? 'Could not update the pin.');
      },
    );
    return true;
  }

  /// Adds or removes the user's [emoji] on [messageId]. [onRefused] gets the
  /// server's reason if it said no. Returns false, sending nothing, if there's
  /// no socket.
  bool toggleReaction({
    required String messageId,
    required String emoji,
    void Function(String reason)? onRefused,
  }) {
    final socket = _socket;
    if (socket == null) return false;
    socket.emitWithAck(
      CommunityEvents.toggleMessageReaction,
      {'room_id': roomId, 'messageId': messageId, 'emoji': emoji},
      (response) {
        if (!_active) return;
        final json = _json(response is List && response.isNotEmpty ? response.first : response);
        if (json == null || json['ok'] == true) return;
        onRefused?.call(json['message']?.toString() ?? 'Could not add that reaction.');
      },
    );
    return true;
  }

  void _join() =>
      _socket?.emit(CommunityEvents.joinRoom, {'room_id': roomId, 'roomName': roomName});

  static const _keep = Object();

  void _setStatus({bool? connected, bool? joined, Object? joinError = _keep}) {
    final c = connected ?? this.connected;
    final j = joined ?? this.joined;
    final e = identical(joinError, _keep) ? this.joinError : joinError as String?;
    if (c == this.connected && j == this.joined && e == this.joinError) return;
    this.connected = c;
    this.joined = j;
    this.joinError = e;
    onStatusChanged();
  }

  void _onConnect(dynamic _) {
    if (!_active) return;
    Log.info('[CommunitySocket] Connected, joining room');
    _setStatus(connected: true, joinError: null);
    _join();
  }

  void _onDisconnect(dynamic reason) {
    if (!_active) return;
    Log.info('[CommunitySocket] Disconnected: $reason');
    // Room membership lives on the server socket; a new connection starts
    // outside the room, so `joined` must not carry over the gap.
    _setStatus(connected: false, joined: false);
  }

  void _onJoinSuccess(dynamic data) {
    if (!_active) return;
    final json = _json(data);
    Log.info('[CommunitySocket] Joined room: ${json?['room_id']}');
    final limits = json?['mediaLimits'];
    final wasAdmin = isAdmin;
    final wasEnabled = assistant.enabled;
    final alreadyJoined = joined && joinError == null;
    isAdmin = limits is Map && limits['isAdmin'] == true;
    assistant = ChummeRoomSettings.fromJson(json?['assistant']) ?? ChummeRoomSettings.fallback;
    _setStatus(joined: true, joinError: null);
    if (alreadyJoined && (wasAdmin != isAdmin || wasEnabled != assistant.enabled)) {
      onStatusChanged();
    }
  }

  void _onChummeStatus(dynamic data) {
    if (!_active) return;
    final json = _json(data);
    if (json == null || json['room_id']?.toString() != roomId) return;
    final status = ChummeStatus.fromJson(json);
    if (status != null) onChummeStatus?.call(status);
  }

  void _onPinsUpdated(dynamic data) {
    if (!_active) return;
    final json = _json(data);
    if (json == null || json['room_id']?.toString() != roomId) return;
    onPins?.call(unwrapList(json['pins']).map(RoomMessage.fromJson).toList());
  }

  void _onJoinFailed(dynamic data) {
    if (!_active) return;
    final message = _json(data)?['message']?.toString();
    Log.warn('[CommunitySocket] Join failed: $message');
    _setStatus(joined: false, joinError: message ?? 'Join failed');
  }

  void _onNotAllowed(dynamic data) {
    if (!_active) return;
    final message = _json(data)?['message']?.toString();
    Log.warn('[CommunitySocket] Not allowed: $message');
    // Also the reply to a refused join; without this the composer just waits.
    if (!joined) {
      _setStatus(joinError: message ?? 'Not allowed in this room');
    } else {
      // In the room already, so it's a send the server turned down.
      onSendError?.call(message ?? 'Message not sent.');
    }
  }

  void _onError(dynamic data) {
    if (!_active) return;
    // The server sends `{message}`; socket.io's own errors arrive here too,
    // in other shapes, and aren't about a send.
    final message = _json(data)?['message']?.toString();
    if (message == null || message.isEmpty) {
      Log.warn('[CommunitySocket] Socket error: $data');
      return;
    }
    Log.warn('[CommunitySocket] Server error: $message');
    if (message == _chummeReplyError) return;
    onSendError?.call(message);
  }

  void _onRoomMessage(dynamic data) {
    if (!_active) return;
    final json = _json(data);
    // The broadcast goes to every room this socket is in.
    if (json == null || json['room_id']?.toString() != roomId) return;
    onMessage(RoomMessage.fromJson(json));
  }

  void _onReactionUpdated(dynamic data) {
    if (!_active) return;
    final json = _json(data);
    if (json == null || json['room_id']?.toString() != roomId) return;
    final messageId = json['messageId']?.toString();
    if (messageId == null) return;
    onReactions?.call(messageId, MessageReaction.listFromJson(json['reactions']));
  }

  void _onPresence(dynamic data) {
    if (!_active) return;
    final json = _json(data);
    if (json != null) onPresence(json);
  }

  static Json? _json(dynamic data) => data is Map ? Map<String, dynamic>.from(data) : null;
}
