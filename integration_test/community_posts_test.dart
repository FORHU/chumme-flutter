import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/providers/chat_language_provider.dart';
import 'package:chumme/features/community/screens/chat_room_screen.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/features/community/fake_repository.dart';
import '../test/features/community/fake_room_socket.dart';
import '../test/features/community/fake_voice_player.dart';

// Runs the production room widgets on Android with isolated room data.
// Publishing, reacting and pinning here never changes a shared live room.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const user = AppUser(id: 'owner', email: '', username: 'owner', name: 'Room owner');
  const author = MessageAuthor(id: 'owner', username: 'owner', name: 'Room owner');
  final post = RoomMessage(id: 'post', content: 'Meet the community this Friday',
    createdAt: DateTime(2026, 12, 18), author: author, authorId: 'owner',
    isPost: true, replyCount: 1);

  Future<FakeRoomSocket> open(WidgetTester tester, {required bool admin}) async {
    final socket = FakeRoomSocket(connected: true);
    final repo = FakeRepository()
      ..history.complete([RoomMessage(id: 'chat', content: 'Welcome to the room',
        createdAt: DateTime(2026, 12, 18), author: author, authorId: 'owner')])
      ..posts = [post]
      ..pins = [post];
    repo.onThread = (_) async => [RoomMessage(id: 'comment', content: 'See you on Friday',
      createdAt: DateTime(2026, 12, 18), author: author, authorId: 'owner',
      parentMessageId: 'post', parentIsPost: true)];
    await tester.pumpWidget(ProviderScope(key: UniqueKey(), overrides: [
      communityRepositoryProvider.overrideWithValue(repo),
      ensureRoomSocketProvider.overrideWithValue(() async => socket),
      currentUserProvider.overrideWithValue(user),
      chatLanguageStorageProvider.overrideWithValue(InMemoryChatLanguageStorage()),
    ], child: MaterialApp(theme: buildChummeTheme(),
      home: const ChatRoomScreen(roomId: 'test-room', roomName: 'Community preview'))));
    await tester.pumpAndSettle();
    socket.fire('join_room_success', {'room_id': 'test-room', 'mediaLimits': {'isAdmin': admin}});
    await tester.pumpAndSettle();
    return socket;
  }

  testWidgets('member opens comments and pins remain above both tabs', (tester) async {
    await open(tester, admin: false);
    expect(find.textContaining('Meet the community', findRichText: true), findsWidgets);
    expect(find.text('Pinned message'), findsOneWidget);
    expect(find.byTooltip('Unpin message'), findsNothing);
    await tester.tap(find.text('View 1 comment'));
    await tester.pumpAndSettle();
    expect(find.text('Comments'), findsOneWidget);
    expect(find.textContaining('See you on Friday', findRichText: true), findsOneWidget);
    Navigator.of(tester.element(find.text('Comments'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Chat'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to the room'), findsOneWidget);
    expect(find.text('Pinned message'), findsOneWidget);
    await tester.longPress(find.text('Welcome to the room'));
    await tester.pumpAndSettle();
    expect(find.text('Pin'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner creates a post and unpins the shared announcement', (tester) async {
    final socket = await open(tester, admin: true);
    expect(find.byTooltip('Unpin message'), findsOneWidget);
    await tester.tap(find.byTooltip('Unpin message'));
    await tester.pumpAndSettle();
    expect(find.text('Pinned message'), findsNothing);
    await tester.tap(find.textContaining('Share something'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Doors open at 7');
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    final sent = socket.emitted.last;
    expect(sent.$1, 'send_message_to_room');
    expect((sent.$2 as Map)['isPost'], isTrue);
    expect(tester.takeException(), isNull);
  });
}
