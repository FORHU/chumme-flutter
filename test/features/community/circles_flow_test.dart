import 'package:chumme/ds/debouncer.dart';
import 'package:chumme/app/router.dart';
import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/network/connectivity.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/room_category.dart';
import 'package:chumme/features/community/providers/chat_language_provider.dart';
import 'package:chumme/features/community/screens/chat_room_screen.dart';
import 'package:chumme/features/community/screens/circles_screen.dart';
import 'package:chumme/features/community/screens/subcategory_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'fake_repository.dart';
import 'fake_room_socket.dart';
import 'fake_voice_player.dart';

const kpopId = '11111111-1111-4111-8111-111111111111';
const soccerId = '22222222-2222-4222-8222-222222222222';

void main() {
  const me = AppUser(id: 'me', email: 'me@x.y', username: 'me', name: 'Me');

  late FakeRepository repo;
  late FakeRoomSocket socket;

  /// Called from each test body; see [FakeRepository] for why not `setUp`.
  void setUpFakes() {
    repo = FakeRepository();
    repo.onCategories = () async => const [
      RoomCategory(
        id: kpopId,
        name: 'K-pop',
        description: 'All things idols',
        membersCount: 1200,
        tags: ['Music'],
      ),
      RoomCategory(id: soccerId, name: 'Soccer', membersCount: 1),
    ];
    repo.onSubcategories = (id) async => id == kpopId
        ? const [
            RoomSubCategory(id: 'room1', name: 'BTS Army', membersCount: 42, isLive: true),
            RoomSubCategory(id: 'room2', name: 'Blinks', membersCount: 7),
          ]
        : const [];
    socket = FakeRoomSocket(connected: true);
  }

  /// The rooms list has a pulsing LIVE badge, so pumpAndSettle never settles
  /// there; step past transitions and sheets instead.
  Future<void> settleRooms(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  /// The Circles branch of the app router, without the auth guard and shell.
  Future<void> pumpCircles(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: Routes.community,
      routes: [
        GoRoute(
          path: Routes.community,
          builder: (_, _) => const CirclesScreen(),
          routes: [
            GoRoute(
              path: 'subcategory',
              builder: (_, s) => SubcategoryScreen(
                categoryId: s.uri.queryParameters['categoryId'] ?? '',
                categoryName: s.uri.queryParameters['categoryName'] ?? '',
              ),
            ),
            GoRoute(
              path: 'chat-room',
              builder: (_, s) => ChatRoomScreen(
                roomId: s.uri.queryParameters['roomId'] ?? '',
                roomName: s.uri.queryParameters['roomName'] ?? '',
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          communityRepositoryProvider.overrideWithValue(repo),
          ensureRoomSocketProvider.overrideWithValue(() async => socket),
          currentUserProvider.overrideWithValue(me),
          isOnlineProvider.overrideWithValue(const AsyncData(true)),
          chatLanguageStorageProvider.overrideWithValue(InMemoryChatLanguageStorage()),
        ],
        child: MaterialApp.router(theme: buildChummeTheme(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('list → Circle → room opens the chat room', (tester) async {
    setUpFakes();
    await pumpCircles(tester);
    expect(find.text('Circles'), findsOneWidget);
    expect(find.text('K-pop'), findsOneWidget);
    expect(find.text('1,200 members · Music'), findsOneWidget);
    expect(find.text('1 member'), findsOneWidget);

    // The live badge pulses forever, so from here on pumpAndSettle never
    // settles; step past the page transition instead.
    Future<void> transition() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    await tester.tap(find.text('K-pop'));
    await transition();
    expect(repo.calls, contains('subcategories $kpopId'));
    expect(find.text('All things idols'), findsOneWidget);
    expect(find.text('BTS Army'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);

    await tester.tap(find.text('BTS Army'));
    await transition();
    expect(find.byType(ChatRoomScreen), findsOneWidget);
    expect(repo.calls, containsAllInOrder(['join room1', 'messages room1']));

    repo.history.complete([]);
    await transition();
    expect(find.text('No messages yet'), findsOneWidget);
    expect(socket.emitted.last.$1, 'join_room');
  });

  testWidgets('search finds Circles by name or tag, with a no-match state', (tester) async {
    setUpFakes();
    await pumpCircles(tester);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'music');
    await tester.pump(searchDebounce);
    expect(find.text('K-pop'), findsOneWidget);
    expect(find.text('Soccer'), findsNothing);

    await tester.enterText(find.byType(TextField), 'chess');
    await tester.pump(searchDebounce);
    expect(find.text('No results for “chess”'), findsOneWidget);
    expect(find.text('Start a circle'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Clear search'), findsOneWidget);

    // As RN: the first press clears, the second closes.
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(find.text('Soccer'), findsOneWidget, reason: 'back on the full list');
  });

  testWidgets('picking a search result opens its rooms', (tester) async {
    setUpFakes();
    await pumpCircles(tester);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'soc');
    await tester.pump();
    await tester.tap(find.text('Soccer'));
    await tester.pumpAndSettle();
    expect(find.text('No circles here yet'), findsOneWidget);
  });

  testWidgets('+ starts a room in the Circle', (tester) async {
    setUpFakes();
    await pumpCircles(tester);
    await tester.tap(find.text('K-pop'));
    await settleRooms(tester);

    await tester.tap(find.byTooltip('Create subcategory'));
    await settleRooms(tester);
    expect(find.text('Subcategory Name'), findsOneWidget, reason: 'the preview before typing');
    await tester.enterText(find.byType(TextField).first, 'Stan Lounge');
    await tester.pump();
    await tester.tap(find.text('Create Subcategory').last);
    await settleRooms(tester);

    expect(repo.calls, contains('create room Stan Lounge in $kpopId'));
    expect(find.text('Subcategory Name'), findsNothing, reason: 'the sheet closed');
  });

  testWidgets('long-press deletes a room after asking; a refusal is explained', (tester) async {
    setUpFakes();
    repo.onChange = (_) async =>
        throw ApiException(message: 'Please remove all members first.', kind: ApiErrorKind.server);
    await pumpCircles(tester);
    await tester.tap(find.text('K-pop'));
    await settleRooms(tester);

    await tester.longPress(find.text('Blinks'));
    await settleRooms(tester);
    expect(find.text('Delete Sub-category?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await settleRooms(tester);

    expect(repo.calls, contains('delete room room2'));
    expect(find.text('Please remove all members first.'), findsOneWidget);
  });

  testWidgets('long-press on a Circle in the list asks before deleting', (tester) async {
    setUpFakes();
    await pumpCircles(tester);
    await tester.longPress(find.text('Soccer'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Category?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('delete')), isEmpty);
  });

  testWidgets('empty Circle', (tester) async {
    setUpFakes();
    await pumpCircles(tester);
    await tester.tap(find.text('Soccer'));
    await tester.pumpAndSettle();
    expect(find.text('No circles here yet'), findsOneWidget);
  });

  testWidgets('a failed load offers a retry', (tester) async {
    setUpFakes();
    var fail = true;
    final categories = repo.onCategories;
    repo.onCategories = () async {
      if (fail) throw ApiException(message: 'No connection', kind: ApiErrorKind.network);
      return categories();
    };
    await pumpCircles(tester);
    expect(find.text('Unable to load circles'), findsOneWidget);
    expect(find.text('No connection'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('K-pop'), findsOneWidget);
  });

  testWidgets('another user\'s change refetches the list, debounced', (tester) async {
    setUpFakes();
    await pumpCircles(tester);
    final before = repo.calls.where((c) => c == 'categories').length;

    socket.fire('category_created', {});
    socket.fire('category_updated', {});
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c == 'categories').length, before + 1);
  });
}
