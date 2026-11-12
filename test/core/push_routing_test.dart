import 'package:chumme/app/router.dart';
import 'package:chumme/core/push/push_routing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pushLocation', () {
    test('a Circle reply opens that chat', () {
      final location = pushLocation({
        'type': 'room_reply',
        'roomId': 'room-1',
        'roomName': 'BTS Army',
        'messageId': 'm2',
      });
      expect(location, Routes.chatRoomLocation(roomId: 'room-1', roomName: 'BTS Army'));
    });

    test('a reply without a room opens nothing', () {
      expect(pushLocation({'type': 'room_reply', 'roomId': ' '}), isNull);
    });

    test('the test push and unknown types open nothing', () {
      expect(pushLocation({'type': 'test'}), isNull);
      expect(pushLocation({'type': 'something_new'}), isNull);
      expect(pushLocation({}), isNull);
    });
  });

  group('isPushForOpenChat', () {
    final data = {'type': 'room_reply', 'roomId': 'room-1'};

    test('true while that chat is on screen', () {
      final here = Uri.parse(Routes.chatRoomLocation(roomId: 'room-1', roomName: 'x'));
      expect(isPushForOpenChat(data, here), isTrue);
    });

    test('false for another chat or another screen', () {
      final other = Uri.parse(Routes.chatRoomLocation(roomId: 'room-2', roomName: 'x'));
      expect(isPushForOpenChat(data, other), isFalse);
      expect(isPushForOpenChat(data, Uri.parse(Routes.community)), isFalse);
    });
  });
}
