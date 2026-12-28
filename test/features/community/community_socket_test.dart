import 'dart:async';

import 'package:chumme/core/api/json.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_room_socket.dart';

void main() {
  late FakeRoomSocket socket;
  late List<RoomMessage> messages;
  late List<Json> presence;
  late CommunityRoomSocket room;

  setUp(() {
    socket = FakeRoomSocket();
    messages = [];
    presence = [];
    room = CommunityRoomSocket(
      roomId: 'r1',
      roomName: 'BTS Army',
      onMessage: messages.add,
      onPresence: presence.add,
      onStatusChanged: () {},
    );
  });

  // The order RN useCommunitySocket registers in, plus server errors and
  // reactions (not in RN).
  const listeners = [
    'on join_room_success',
    'on join_room_failed',
    'on not_allowed',
    'on error',
    'on send_message_to_room',
    'on message_reaction_updated',
    'on room_pins_updated',
    'on chumme_status',
    'on circle_presence_update',
    'on connect',
    'on disconnect',
  ];

  test('already connected: every listener is registered before join_room', () async {
    socket.connected = true;
    await room.attach(() async => socket);

    expect(socket.log, [...listeners, 'emit join_room']);
    expect(socket.emitted.single.$2, {'room_id': 'r1', 'roomName': 'BTS Army'});
    expect(room.connected, isTrue);
    expect(room.joined, isFalse, reason: 'joined waits for the server ack');

    socket.fire('join_room_success', {'room_id': 'r1'});
    expect(room.joined, isTrue);
  });

  test('not connected yet: joins on the first connect', () async {
    await room.attach(() async => socket);
    expect(socket.log, listeners);

    socket.serverConnect();
    expect(socket.log.last, 'emit join_room');
    expect(room.connected, isTrue);
  });

  test('disconnect clears joined; reconnect joins again', () async {
    socket.connected = true;
    await room.attach(() async => socket);
    socket.fire('join_room_success', {'room_id': 'r1'});

    socket.serverDisconnect();
    expect(room.connected, isFalse);
    expect(room.joined, isFalse);

    socket.serverConnect();
    expect(socket.emitted.where((e) => e.$1 == 'join_room'), hasLength(2));
    expect(room.joined, isFalse, reason: 'not until the new join is acked');
  });

  test('join_room_failed clears joined', () async {
    socket.connected = true;
    await room.attach(() async => socket);
    socket.fire('join_room_success', {'room_id': 'r1'});
    socket.fire('join_room_failed', {'message': 'full'});
    expect(room.joined, isFalse);
  });

  test('a refused join keeps the reason until the next attempt', () async {
    socket.connected = true;
    await room.attach(() async => socket);

    socket.fire('not_allowed', {'message': 'Members only'});
    expect(room.joinError, 'Members only');
    expect(room.joined, isFalse);

    socket.serverDisconnect();
    socket.serverConnect();
    expect(room.joinError, isNull, reason: 'a new join is under way');

    socket.fire('join_room_failed', {});
    expect(room.joinError, 'Join failed');
    socket.fire('join_room_success', {'room_id': 'r1'});
    expect(room.joinError, isNull);
    expect(room.joined, isTrue);
  });

  group('a refused send', () {
    late List<String> sendErrors;

    setUp(() async {
      sendErrors = [];
      room = CommunityRoomSocket(
        roomId: 'r1',
        roomName: 'BTS Army',
        onMessage: messages.add,
        onPresence: presence.add,
        onStatusChanged: () {},
        onSendError: sendErrors.add,
      );
      socket.connected = true;
      await room.attach(() async => socket);
      socket.fire('join_room_success', {'room_id': 'r1'});
    });

    test("the server's error is passed on with its reason", () {
      socket.fire('error', {'message': "Couldn't shorten this video to 30 seconds."});
      expect(sendErrors, ["Couldn't shorten this video to 30 seconds."]);
    });

    test('not_allowed once joined is a refused send, not a refused join', () {
      socket.fire('not_allowed', {'message': 'Missing required fields'});
      expect(sendErrors, ['Missing required fields']);
      expect(room.joinError, isNull);
      expect(room.joined, isTrue);
    });

    test("a failed @chumme reply isn't about anything we sent", () {
      socket.fire('error', {'message': 'Chumme failed to respond'});
      expect(sendErrors, isEmpty);
    });

    test("socket.io's own errors, with no message, are ignored", () {
      socket.fire('error', 'xhr poll error');
      socket.fire('error', {});
      expect(sendErrors, isEmpty);
    });
  });

  test('detach emits leave_room, then removes only its own listeners', () async {
    socket.connected = true;
    void otherScreen(dynamic _) {}
    socket.handlers['connect'] = [otherScreen];

    await room.attach(() async => socket);
    socket.log.clear();
    room.detach();

    expect(socket.log.first, 'emit leave_room');
    expect(socket.emitted.last.$2, {'room_id': 'r1', 'roomName': 'BTS Army'});
    expect(socket.log.skip(1), listeners.map((e) => e.replaceFirst('on', 'off')));
    expect(socket.handlers['connect'], [otherScreen]);
    expect(socket.listenerCount('send_message_to_room'), 0);
    expect(room.joined, isFalse);
  });

  test('detach before the socket resolves never joins', () async {
    final pending = Completer<RoomSocket>();
    final attaching = room.attach(() => pending.future);
    room.detach();
    socket.connected = true;
    pending.complete(socket);
    await attaching;

    expect(socket.log, isEmpty);
  });

  test('a second attach is ignored', () async {
    socket.connected = true;
    await Future.wait([room.attach(() async => socket), room.attach(() async => socket)]);
    expect(socket.emitted.where((e) => e.$1 == 'join_room'), hasLength(1));
    expect(socket.listenerCount('connect'), 1);
  });

  test('passes on only this room\'s messages', () async {
    await room.attach(() async => socket);
    socket.fire('send_message_to_room', {'id': 'm1', 'room_id': 'r1', 'content': 'hi'});
    socket.fire('send_message_to_room', {'id': 'm2', 'room_id': 'other', 'content': 'no'});
    socket.fire('send_message_to_room', {'id': 'm3', 'content': 'no room id'});
    expect(messages.map((m) => m.id), ['m1']);
  });

  test('sendMessage emits the server payload', () async {
    socket.connected = true;
    await room.attach(() async => socket);
    room.sendMessage(message: 'hello');
    final (event, data) = socket.emitted.last;
    expect(event, 'send_message_to_room');
    expect(data, {'room_id': 'r1', 'message': 'hello', 'roomName': 'BTS Army'});
  });

  test('a voice note carries the file id, duration and waveform', () async {
    socket.connected = true;
    await room.attach(() async => socket);
    room.sendMessage(
      message: 'Voice Message',
      voiceMessageId: 'f1',
      duration: 4,
      waveform: const [0.1, 0.9],
      parentMessageId: 'p1',
    );
    expect(socket.emitted.last.$2, {
      'room_id': 'r1',
      'message': 'Voice Message',
      'roomName': 'BTS Army',
      'voiceMessageId': 'f1',
      'parentMessageId': 'p1',
      'duration': 4,
      'waveform': [0.1, 0.9],
    });
  });

  test('a video note carries the file id and duration', () async {
    socket.connected = true;
    await room.attach(() async => socket);
    room.sendMessage(
      message: 'Video Message',
      videoMessageId: 'f2',
      duration: 12,
      parentMessageId: 'p1',
    );
    expect(socket.emitted.last.$2, {
      'room_id': 'r1',
      'message': 'Video Message',
      'roomName': 'BTS Army',
      'videoMessageId': 'f2',
      'parentMessageId': 'p1',
      'duration': 12,
    });
  });

  test('a failed ensureSocket is logged, not thrown', () async {
    await room.attach(() async => throw StateError('no server'));
    expect(room.connected, isFalse);
  });
}
