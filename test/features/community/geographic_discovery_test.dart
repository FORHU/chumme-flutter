import 'dart:async';

import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/room_category.dart';
import 'package:chumme/features/community/providers/circles_providers.dart';
import 'package:chumme/features/community/screens/circle_search_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import 'fake_repository.dart';

void main() {
  test('repository sends a bounded geographic window, search and cursor', () async {
    final http = FakeHttp({
      'GET /api/v1/chumme-categories': reply({
        'categories': [
          {'id': 'ph', 'name': 'Nagcarlan'},
        ],
      }),
    });
    final repository = CommunityRepository(http.dio());
    final circles = await repository.categories(
      limit: 100,
      country: 'PH',
      search: ' Nagcarlan ',
      after: 'cursor',
      bounds: (west: 116, south: 4, east: 127, north: 22),
    );
    expect(circles.single.id, 'ph');
    expect(http.requests.single.queryParameters, {
      'limit': 100,
      'country': 'PH',
      'search': 'Nagcarlan',
      'after': 'cursor',
      'bounds': '116.0,4.0,127.0,22.0',
    });
  });

  test('viewport discovery merges with the overview and retains a search selection', () async {
    final repository = FakeRepository();
    repository.onCategories = () async => const [RoomCategory(id: 'overview', name: 'Global')];
    repository.onCategoryBounds = (_) async => const [
      RoomCategory(id: 'local', name: 'Dipuyoy'),
      RoomCategory(id: 'overview', name: 'Global'),
    ];
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(
          const AppUser(id: 'me', email: 'me@example.test', username: 'me', name: 'Me'),
        ),
        communityRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(categoriesProvider, (_, _) {});
    addTearDown(subscription.close);
    expect((await container.read(categoriesProvider.future)).map((circle) => circle.id), [
      'overview',
    ]);
    container.read(circleBrowseBoundsProvider.notifier).set((
      west: 116,
      south: 4,
      east: 127,
      north: 22,
    ));
    expect((await container.read(categoriesProvider.future)).map((circle) => circle.id), [
      'overview',
      'local',
    ]);
    container
        .read(focusedCircleProvider.notifier)
        .set(const RoomCategory(id: 'searched', name: 'Buboy'));
    expect((await container.read(categoriesProvider.future)).map((circle) => circle.id), [
      'overview',
      'local',
      'searched',
    ]);
  });

  testWidgets('search finds a locality outside the loaded overview and ignores stale answers', (
    tester,
  ) async {
    final slow = Completer<List<RoomCategory>>();
    final repository = FakeRepository()
      ..onCategorySearch = (query) => query == 'Dipuyoy'
          ? slow.future
          : Future.value(const [RoomCategory(id: 'new', name: 'Buboy, Nagcarlan, PH · Neighbors')]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [communityRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          theme: buildChummeTheme(brightness: Brightness.light),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showCircleSearch(context, circles: const []),
              child: const Text('Search'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Dipuyoy');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextField), 'Buboy');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Buboy, Nagcarlan, PH · Neighbors'), findsOneWidget);
    slow.complete(const [RoomCategory(id: 'stale', name: 'Dipuyoy')]);
    await tester.pumpAndSettle();
    expect(find.text('Buboy, Nagcarlan, PH · Neighbors'), findsOneWidget);
    expect(find.text('Dipuyoy'), findsNothing);
  });
}
