import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RoomMessage.fromJson', () {
    test('reads a REST history message', () {
      final m = RoomMessage.fromJson({
        'id': 'm1',
        'content': 'hello',
        'createdAt': '2026-10-14T03:00:00.000Z',
        'authorId': 'u1',
        'author': {
          'id': 'u1',
          'username': 'jiwoo',
          'name': 'Kim Jiwoo',
          'avatar': {'fileUrl': 'https://cdn/a.png'},
        },
        '_count': {'replies': 2},
      });
      expect(m.id, 'm1');
      expect(m.content, 'hello');
      expect(m.createdAt.isUtc, isFalse);
      expect(m.createdAt.toUtc(), DateTime.utc(2026, 10, 14, 3));
      expect(m.author?.displayName, 'jiwoo');
      expect(m.author?.avatarUrl, 'https://cdn/a.png');
      expect(m.replyCount, 2);
      expect(m.isFrom('u1'), isTrue);
      expect(m.isOptimistic, isFalse);
    });

    test('reads a socket broadcast: numeric id, author under sender', () {
      final m = RoomMessage.fromJson({
        'id': 42,
        'room_id': 'r1',
        'content': 'hi',
        'sender': {'id': 'u2', 'username': '', 'name': 'Min'},
      });
      expect(m.id, '42');
      expect(m.authorId, 'u2');
      expect(m.author?.displayName, 'Min');
      expect(m.isFrom('u2'), isTrue);
    });

    test('maps the raw voiceMessage shape onto voiceNote', () {
      final m = RoomMessage.fromJson({
        'id': 'v1',
        'content': 'Voice Message',
        'voiceMessage': {
          'fileUrl': 'https://cdn/v.m4a',
          'metaData': {
            'duration': 3,
            'waveform': [0.1, 0.5],
          },
        },
      });
      expect(m.voiceNote?.duration, 3);
      expect(m.voiceNote?.waveform, [0.1, 0.5]);
      expect(m.voiceNote?.audioUrl, 'https://cdn/v.m4a');
    });

    test('maps the raw videoMessage shape onto videoNote', () {
      final m = RoomMessage.fromJson({
        'id': 'v2',
        'content': 'Video Message',
        'videoMessage': {
          'fileUrl': 'https://cdn/v.mp4',
          'metaData': {'duration': 12},
        },
      });
      expect(m.videoNote?.duration, 12);
      expect(m.videoNote?.videoUrl, 'https://cdn/v.mp4');
      expect(m.preview, 'Video Message');
    });

    test('reads the frontend videoNote shape', () {
      final m = RoomMessage.fromJson({
        'id': 'v3',
        'content': '',
        'videoNote': {'videoUrl': 'https://cdn/front.mp4', 'duration': 8.5},
      });
      expect(m.videoNote?.duration, 8.5);
      expect(m.videoNote?.videoUrl, 'https://cdn/front.mp4');
      expect(m.preview, 'Video message');
    });

    test('reads a nested parent message', () {
      final m = RoomMessage.fromJson({
        'id': 'm2',
        'content': 'reply',
        'parentMessageId': 'm1',
        'parentMessage': {
          'id': 'm1',
          'content': 'original',
          'user': {'id': 'u1', 'username': 'jiwoo'},
        },
      });
      expect(m.parentMessage?.preview, 'original');
      expect(m.parentMessage?.author?.username, 'jiwoo');
    });

    test('survives missing and mistyped fields', () {
      final m = RoomMessage.fromJson({'content': 7});
      expect(m.id, startsWith('local-'));
      expect(m.content, '');
      expect(m.author, isNull);
    });
  });

  test('parseRoomMessages unwraps { data } and sorts oldest first', () {
    final list = CommunityRepository.parseRoomMessages({
      'success': true,
      'data': [
        {'id': 'b', 'content': '', 'createdAt': '2026-10-14T03:00:02Z'},
        {'id': 'a', 'content': '', 'createdAt': '2026-10-14T03:00:01Z'},
      ],
      'pagination': {'page': 0, 'limit': 50, 'hasMore': false},
    });
    expect(list.map((m) => m.id), ['a', 'b']);
  });
}
