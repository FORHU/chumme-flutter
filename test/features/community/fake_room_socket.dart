import 'package:chumme/features/community/data/community_socket.dart';

/// Records every `on` / `off` / `emit` in [log], in order, and lets a test
/// play server events with [fire].
class FakeRoomSocket implements RoomSocket {
  FakeRoomSocket({this.connected = false});

  @override
  bool connected;

  final log = <String>[];
  final emitted = <(String, Object?)>[];
  final handlers = <String, List<SocketHandler>>{};

  @override
  void on(String event, SocketHandler handler) {
    log.add('on $event');
    handlers.putIfAbsent(event, () => []).add(handler);
  }

  @override
  void off(String event, SocketHandler handler) {
    log.add('off $event');
    handlers[event]?.remove(handler);
  }

  @override
  void emit(String event, Object? data) {
    log.add('emit $event');
    emitted.add((event, data));
  }

  /// What the server answers to an `emitWithAck`, by event. Unset: it never
  /// answers.
  final ackReplies = <String, Object? Function(Object? data)>{};

  @override
  void emitWithAck(String event, Object? data, void Function(dynamic response) ack) {
    log.add('emitWithAck $event');
    emitted.add((event, data));
    final reply = ackReplies[event];
    if (reply != null) ack(reply(data));
  }

  void fire(String event, [Object? data]) {
    for (final handler in [...?handlers[event]]) {
      handler(data);
    }
  }

  /// Server side of a (re)connect: flips [connected] and fires `connect`.
  void serverConnect() {
    connected = true;
    fire('connect');
  }

  void serverDisconnect() {
    connected = false;
    fire('disconnect', 'transport close');
  }

  int listenerCount(String event) => handlers[event]?.length ?? 0;
}
