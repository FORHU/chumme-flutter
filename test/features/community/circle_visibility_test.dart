import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/features/community/data/circle_drafts.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/room_category.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

final _sunset = colorThemes.firstWhere((t) => t.id == defaultColorTheme);

RoomCategory _parse(Map<String, Object?> json) => RoomCategory.fromJson({'id': 'c1', ...json});

void main() {
  group('reading a Circle', () {
    test('one from before visibility existed is public, open to all', () {
      final circle = _parse({'name': 'Old'});
      expect(circle.visibility, CircleVisibility.public);
      expect(circle.canEnter(null), isTrue);
      expect(circle.isVisibleTo('u2'), isTrue);
    });

    test('a private one shows to everyone but takes its code to enter', () {
      final circle = _parse({'visibility': 'PRIVATE', 'ownerId': 'u1'});
      expect(circle.isVisibleTo('u2'), isTrue);
      expect(circle.canEnter('u2'), isFalse);
      expect(circle.canEnter('u1'), isTrue); // its owner
      expect(_parse({'visibility': 'PRIVATE', 'hasAccess': true}).canEnter('u2'), isTrue);
    });

    test('a personal one hides from all but its owner and guests', () {
      final circle = _parse({'visibility': 'PERSONAL', 'ownerId': 'u1'});
      expect(circle.isVisibleTo('u1'), isTrue);
      expect(circle.isVisibleTo('u2'), isFalse);
      expect(circle.isVisibleTo(null), isFalse);
      expect(_parse({'visibility': 'PERSONAL', 'hasAccess': true}).isVisibleTo('u2'), isTrue);
    });

    test('the owner gets the code as keyPassword', () {
      expect(_parse({'visibility': 'PRIVATE', 'keyPassword': 'ABC123'}).code, 'ABC123');
    });
  });

  group('creating one', () {
    test('sends its visibility, and a private one its code', () {
      NewCircle draft(CircleVisibility v, {String? code}) => NewCircle(
        name: 'Ours',
        trait: CircleTrait.none,
        emoji: '🎵',
        theme: _sunset,
        country: 'PH',
        visibility: v,
        code: code,
      );
      final public = draft(CircleVisibility.public).toJson();
      // Public sends neither, so an API without visibility still takes it.
      expect(public.containsKey('visibility'), isFalse);
      expect(public.containsKey('keyPassword'), isFalse);

      final private = draft(CircleVisibility.private, code: 'ABC123').toJson();
      expect(private['visibility'], 'PRIVATE');
      expect(private['keyPassword'], 'ABC123');
    });

    test('a new code is six capital letters or digits', () {
      for (var i = 0; i < 20; i++) {
        expect(newCircleCode(), matches(RegExp(r'^[A-Z0-9]{6}$')));
      }
    });
  });

  group('repository', () {
    test('join and access calls hit their endpoints with their bodies', () async {
      final http = FakeHttp({
        'POST /api/v1/chumme-categories/c1/join': reply({'message': 'ok'}),
        'GET /api/v1/chumme-categories/c1/access': reply({
          'users': [
            {'id': 'u2', 'username': 'mika', 'name': 'Mika'},
            {
              'userId': 'u3',
              'user': {'id': 'u3', 'username': 'jo'},
            },
          ],
        }),
        'POST /api/v1/chumme-categories/c1/access': reply({'message': 'ok'}),
        'DELETE /api/v1/chumme-categories/c1/access/u2': reply({'message': 'ok'}),
      });
      final repo = CommunityRepository(http.dio(throwOnStatus: true));

      await repo.joinCategory('c1', 'ABC123');
      final guests = await repo.categoryAccess('c1');
      await repo.grantCategoryAccess('c1', 'mika');
      await repo.revokeCategoryAccess('c1', 'u2');

      expect(guests.map((g) => (g.id, g.username)), [('u2', 'mika'), ('u3', 'jo')]);
      expect(http.requests.map((r) => '${r.method} ${r.path}'), [
        'POST /api/v1/chumme-categories/c1/join',
        'GET /api/v1/chumme-categories/c1/access',
        'POST /api/v1/chumme-categories/c1/access',
        'DELETE /api/v1/chumme-categories/c1/access/u2',
      ]);
      expect(http.requests[0].data, {'keyPassword': 'ABC123'});
      expect(http.requests[2].data, {'username': 'mika'});
    });

    test('a wrong code comes back with the server’s reason', () async {
      final http = FakeHttp({
        'POST /api/v1/chumme-categories/c1/join': reply({'message': 'Wrong code'}, status: 403),
      });
      final repo = CommunityRepository(http.dio(throwOnStatus: true));
      await expectLater(
        repo.joinCategory('c1', 'NOPE00'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Wrong code')),
      );
    });
  });
}
