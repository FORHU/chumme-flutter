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
  late List<RoomSubCategory> soccerRooms;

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
        ownerId: 'me',
      ),
      RoomCategory(id: soccerId, name: 'Soccer', membersCount: 1),
    ];
    soccerRooms = const [];
    repo.onSubcategories = (id) async => id == kpopId
        ? const [
            RoomSubCategory(id: 'room2', name: 'Blinks', membersCount: 70),
            RoomSubCategory(id: 'room1', name: 'BTS Army', membersCount: 42, isLive: true),
          ]
        : soccerRooms;
    repo.onChange = (call) async {
      if (call == 'create room') soccerRooms = const [RoomSubCategory(id: 'room3', name: 'Soccer')];
    };
    socket = FakeRoomSocket(connected: true);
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
              path: 'chat-room',
              builder: (_, s) => ChatRoomScreen(
                roomId: s.uri.queryParameters['roomId'] ?? '',
                roomName: s.uri.queryParameters['roomName'] ?? '',
                communityAdminId: s.uri.queryParameters['communityAdminId'] ?? '',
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

  testWidgets('tapping a Circle opens its chat, live room first', (tester) async {
    setUpFakes();
    await pumpCircles(tester);
    expect(find.text('Circles'), findsOneWidget);
    expect(find.text('K-pop'), findsOneWidget);
    expect(find.text('1,200 members · Music'), findsOneWidget);
    expect(find.text('1 member'), findsOneWidget);

    Future<void> transition() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    await tester.tap(find.text('K-pop'));
    await transition();
    expect(find.byType(ChatRoomScreen), findsOneWidget);
    expect(
      tester.widget<ChatRoomScreen>(find.byType(ChatRoomScreen)).communityAdminId,
      'me',
      reason: 'the Circle creator keeps admin tools in its rooms',
    );
    expect(
      repo.calls,
      containsAllInOrder(['subcategories $kpopId', 'join room1', 'messages room1']),
      reason: 'the live room wins over the busier one',
    );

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

  testWidgets('picking a search result opens its chat', (tester) async {
    setUpFakes();
    await pumpCircles(tester);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'k-p');
    await tester.pump();
    await tester.tap(find.text('K-pop'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(ChatRoomScreen), findsOneWidget);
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

  testWidgets('deleting an owned Circle bulk-deletes its rooms first', (tester) async {
    setUpFakes();
    var deleteAttempts = 0;
    repo.onChange = (call) async {
      if (call != 'delete circle') return;
      deleteAttempts++;
      if (deleteAttempts == 1) {
        throw ApiException(
          message:
              'Cannot delete category with active subcategories. '
              'Please delete all subcategories first.',
          kind: ApiErrorKind.server,
          statusCode: 400,
        );
      }
    };

    await pumpCircles(tester);
    await tester.longPress(find.text('K-pop'));
    await tester.pumpAndSettle();
    expect(find.text('Community conversations and tools'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Category?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('bulk delete rooms $kpopId room2,room1'));
    expect(repo.calls.where((c) => c == 'delete circle $kpopId'), hasLength(2));
    expect(find.textContaining('Couldn’t delete'), findsNothing);
  });

  testWidgets('a non-owner never bulk-deletes a Circle’s rooms', (tester) async {
    setUpFakes();
    repo.onChange = (call) async {
      if (call == 'delete circle') {
        throw ApiException(
          message: 'Only the Circle’s owner can do that',
          kind: ApiErrorKind.server,
          statusCode: 403,
        );
      }
    };

    await pumpCircles(tester);
    await tester.longPress(find.text('Soccer'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('bulk delete rooms')), isEmpty);
    expect(find.text('Only the Circle’s owner can do that'), findsOneWidget);
  });

  testWidgets('a Circle without rooms gets one, named after it, and opens it', (tester) async {
    setUpFakes();
    await pumpCircles(tester);
    await tester.tap(find.text('Soccer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(repo.calls, containsAllInOrder(['create room Soccer in $soccerId', 'join room3']));
    expect(find.byType(ChatRoomScreen), findsOneWidget);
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
