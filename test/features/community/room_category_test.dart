import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/room_category.dart';
import 'package:chumme/features/community/widgets/circle_row.dart';
import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chumme/ds/color_utils.dart';

void main() {
  group('parseCategories', () {
    test('reads { categories } and flattens the visual design like RN', () {
      final list = CommunityRepository.parseCategories({
        'categories': [
          {
            'id': 'c1',
            'name': 'K-pop',
            'description': 'All things idols',
            'populationCount': 1200,
            'membersCount': 3,
            'emojiIcon': '🎵',
            'tags': ['legacy'],
            'chummeVisualDesign': {
              'emojiIcon': '🎤',
              'colorSet': {'primary': '#A53860'},
              'tags': ['Music', 'Korea'],
            },
          },
        ],
      });
      final c = list.single;
      expect(c.name, 'K-pop');
      expect(c.membersCount, 1200, reason: 'populationCount wins');
      expect(c.emojiIcon, '🎤', reason: 'chummeVisualDesign wins');
      expect(c.colorHex, '#A53860');
      expect(c.tags, ['Music', 'Korea']);
    });

    test('falls back to flat fields, colour gradient, and legacy color', () {
      final list = CommunityRepository.parseCategories({
        'data': {
          'categories': [
            {
              'id': 'c1',
              'name': 'A',
              'colorSet': {
                'gradient': ['#112233'],
              },
            },
            {'id': 'c2', 'name': 'B', 'color': '#445566', 'imageUrl': ''},
          ],
        },
      });
      expect(list[0].colorHex, '#112233');
      expect(list[0].membersCount, 0);
      expect(list[1].colorHex, '#445566');
      expect(list[1].imageUrl, isNull, reason: 'empty string is no image');
    });

    test('anything else is an empty list', () {
      expect(CommunityRepository.parseCategories({'message': 'ok'}), isEmpty);
      expect(CommunityRepository.parseCategories(null), isEmpty);
    });
  });

  test('parseSubcategories reads members from _count like RN', () {
    final list = CommunityRepository.parseSubcategories({
      'subCategories': [
        {
          'id': 's1',
          'name': 'Fan chat',
          'categoryId': 'c1',
          '_count': {'userChatRooms': 7, 'rooms': 1},
          'isLive': true,
          'activeVideoId': 'yt1',
        },
        {
          'id': 's2',
          'name': 'Quiet',
          '_count': {'rooms': 2},
        },
      ],
    });
    expect(list[0].membersCount, 7);
    expect(list[0].isLive, isTrue);
    expect(list[0].activeVideoId, 'yt1');
    expect(list[1].membersCount, 2);
    expect(list[1].isLive, isFalse);
  });

  test('subcategories skips the call for a non-UUID id', () async {
    // A real call would fail: this Dio has no base URL.
    final repo = CommunityRepository(Dio());
    expect(await repo.subcategories('not-a-uuid'), isEmpty);
  });

  test('category search matches name or tag, ignoring case', () {
    const c = RoomCategory(id: 'c1', name: 'BTS Army', tags: ['K-pop']);
    expect(c.matches(''), isTrue);
    expect(c.matches('army'), isTrue);
    expect(c.matches(' KPOP '), isFalse);
    expect(c.matches('k-pop'), isTrue);
    expect(c.matches('soccer'), isFalse);
  });

  test('parseHexColor', () {
    expect(parseHexColor('#A53860'), const Color(0xFFA53860));
    expect(parseHexColor('fff'), const Color(0xFFFFFFFF));
    expect(parseHexColor('#80A53860'), const Color(0x80A53860));
    expect(parseHexColor('red'), isNull);
    expect(parseHexColor(null), isNull);
  });

  test('formatMembers', () {
    expect(formatMembers(0), '0 members');
    expect(formatMembers(1), '1 member');
    expect(formatMembers(1234567), '1,234,567 members');
  });
}
