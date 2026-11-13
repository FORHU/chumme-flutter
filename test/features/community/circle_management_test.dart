import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/features/community/data/circle_drafts.dart';
import 'package:chumme/features/community/data/circle_location.dart';
import 'package:chumme/features/community/data/circle_search.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/room_category.dart';
import 'package:chumme/features/community/globe/country_centroids.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

final _sunset = colorThemes.firstWhere((t) => t.id == defaultColorTheme);

RoomCategory circle(String name, {int members = 0, List<String> tags = const []}) =>
    RoomCategory(id: name, name: name, membersCount: members, tags: tags);

void main() {
  group('drafts send what RN sends', () {
    test('a Circle carries its country, pin and colour set', () {
      final json = NewCircle(
        name: 'Music Lovers',
        trait: CircleTrait.communities,
        emoji: '🎵',
        theme: _sunset,
        country: 'PH',
        position: (lng: 121.0, lat: 14.6),
      ).toJson();
      expect(json['traits'], 'COMMUNITIES');
      expect(json['targetCountries'], ['PH']);
      expect(json['position'], {'x': 121.0, 'y': 14.6});
      expect((json['colorSet'] as Map)['primary'], '#FF416C');
      expect(json.containsKey('note'), isFalse); // no empty description sent
      expect(json['isAd'], isFalse);
    });

    test('a room is filed under its Circle as chummeCategoryId', () {
      final json = NewRoom(name: 'Chill', circleId: 'c1', ownerId: 'u1', theme: _sunset).toJson();
      expect(json['chummeCategoryId'], 'c1');
      expect(json['ownerId'], 'u1');
    });
  });

  group('repository', () {
    test('create, delete and leave hit RN endpoints', () async {
      final http = FakeHttp({
        'POST /api/v1/chumme-categories/create': reply({
          'message': 'ok',
          'category': {'id': 'new', 'name': 'Music Lovers'},
        }),
        'DELETE /api/v1/chumme-categories/c1': reply({'message': 'ok'}),
        'POST /api/v1/chumme-subcategories/create': reply({'message': 'ok'}),
        'DELETE /api/v1/chumme-subcategories/r1': reply({'message': 'ok'}),
        'DELETE /api/v1/user-chat/leave/r1': reply({'message': 'ok'}),
      });
      final repo = CommunityRepository(http.dio(throwOnStatus: true));

      final created = await repo.createCategory(
        NewCircle(
          name: 'Music Lovers',
          trait: CircleTrait.none,
          emoji: '🎵',
          theme: _sunset,
          country: 'PH',
        ),
      );
      expect(created.id, 'new');
      await repo.deleteCategory('c1');
      await repo.createSubcategory(
        NewRoom(name: 'Chill', circleId: 'c1', ownerId: 'u1', theme: _sunset),
      );
      await repo.deleteSubcategory('r1');
      await repo.leaveRoom('r1');
      expect(http.requests.map((r) => '${r.method} ${r.path}'), [
        'POST /api/v1/chumme-categories/create',
        'DELETE /api/v1/chumme-categories/c1',
        'POST /api/v1/chumme-subcategories/create',
        'DELETE /api/v1/chumme-subcategories/r1',
        'DELETE /api/v1/user-chat/leave/r1',
      ]);
    });

    test("a refusal comes back with the server's own reason", () async {
      final http = FakeHttp({
        'DELETE /api/v1/chumme-categories/c1': reply({
          'message': 'Please delete all subcategories first.',
        }, status: 400),
      });
      final repo = CommunityRepository(http.dio(throwOnStatus: true));
      await expectLater(
        repo.deleteCategory('c1'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Please delete all subcategories first.',
          ),
        ),
      );
    });

    test('rooms are bulk-deleted through the Circle endpoint', () async {
      final http = FakeHttp({
        'POST /api/v1/chumme-categories/c1/subcategories/bulk-delete': reply({
          'message': '2 subcategories deleted successfully',
        }),
      });
      final repo = CommunityRepository(http.dio(throwOnStatus: true));

      await repo.bulkDeleteSubcategories('c1', ['r1', 'r2']);

      expect(http.requests.single.method, 'POST');
      expect(http.requests.single.path, '/api/v1/chumme-categories/c1/subcategories/bulk-delete');
      expect(http.requests.single.data, {
        'ids': ['r1', 'r2'],
      });
    });

    test('a message is deleted through the room-message endpoint', () async {
      final http = FakeHttp({
        'DELETE /api/v1/room-messages/m1': reply({'message': 'Message deleted'}),
      });
      final repo = CommunityRepository(http.dio(throwOnStatus: true));

      await repo.deleteMessage('m1');

      expect(http.requests.single.method, 'DELETE');
      expect(http.requests.single.path, '/api/v1/room-messages/m1');
    });
  });

  group('search', () {
    final circles = [
      circle('K-Pop Fans', members: 10),
      circle('Pop Classics', members: 50),
      circle('pop', members: 1),
      circle('Gamers', members: 99, tags: ['pop culture']),
    ];

    test('exact, then prefix, then the rest; busiest first within each', () {
      expect(searchCircles(circles, 'POP').map((c) => c.name), [
        'pop',
        'Pop Classics',
        'Gamers', // by tag
        'K-Pop Fans',
      ]);
      expect(searchCircles(circles, '  '), isEmpty);
    });

    test('before typing: the busiest four', () {
      expect(busiestCircles(circles, count: 2).map((c) => c.name), ['Gamers', 'Pop Classics']);
    });
  });

  group('placing a new Circle', () {
    test('the picker offers only placeable countries, named and sorted', () {
      final names = supportedCountries.map((c) => c.name).toList();
      expect(names, [...names]..sort());
      expect(supportedCountries.firstWhere((c) => c.code == 'GB').name, 'United Kingdom');
      expect(supportedCountries.every((c) => countryCentroid(c.code) != null), isTrue);
    });

    test('the nearest supported country stands in for a failed geocode', () {
      expect(nearestSupportedCountry(121.0, 14.6), 'PH'); // Manila
      expect(nearestSupportedCountry(13.4, 52.5), 'DE'); // Berlin
    });

    test('the country code is read from every Mapbox v6 shape', () {
      Map<String, Object> answer(Map<String, Object> props) => {
        'features': [
          {'properties': props},
        ],
      };
      expect(countryCodeFromGeocode(answer({'country_code': 'ph'})), 'PH');
      expect(
        countryCodeFromGeocode(
          answer({
            'context': {
              'country': {'country_code': 'jp'},
            },
          }),
        ),
        'JP',
      );
      expect(countryCodeFromGeocode(answer({'short_code': 'us-ca'})), 'US');
      expect(countryCodeFromGeocode({'features': <Object>[]}), isNull);
    });
  });
}
