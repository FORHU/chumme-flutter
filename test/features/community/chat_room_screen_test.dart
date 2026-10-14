import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/network/connectivity.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/screens/chat_room_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';
import 'fake_room_socket.dart';

void main() {
  const me = AppUser(id: 'me', email: 'me@x.y', username: 'me', name: 'Me');

  testWidgets('shows history, then sends once the room is joined', (tester) async {
    final repo = FakeRepository();
    final socket = FakeRoomSocket(connected: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          communityRepositoryProvider.overrideWithValue(repo),
          ensureRoomSocketProvider.overrideWithValue(() async => socket),
          currentUserProvider.overrideWithValue(me),
          isOnlineProvider.overrideWithValue(const AsyncData(true)),
        ],
        child: MaterialApp(
          theme: buildChummeTheme(),
          home: const ChatRoomScreen(roomId: 'r1', roomName: 'BTS Army'),
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Connecting...'), findsOneWidget);

    repo.history.complete([
      RoomMessage(
        id: 'a',
        content: 'annyeong',
        createdAt: DateTime(2026, 10, 14, 9, 5),
        author: const MessageAuthor(id: 'u2', username: 'jiwoo'),
        authorId: 'u2',
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('annyeong'), findsOneWidget);
    expect(find.text('jiwoo'), findsOneWidget);
    expect(find.text('09:05'), findsOneWidget);
    // Connected, but the server hasn't acked the join yet.
    expect(find.text('Joining room… messages can’t be sent yet'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();
    final send = find.ancestor(
      of: find.byTooltip('Send message'),
      matching: find.byType(IconButton),
    );
    expect(tester.widget<IconButton>(send).onPressed, isNull, reason: 'not joined yet');

    socket.fire('join_room_success', {'room_id': 'r1'});
    socket.fire('circle_presence_update', {
      'id': 'r1',
      'allUsers': [1, 2],
    });
    await tester.pump();
    expect(find.text('2 members online'), findsOneWidget);
    expect(find.textContaining('can’t be sent'), findsNothing);

    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('hello'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(socket.emitted.last.$1, 'send_message_to_room');
  });

  testWidgets('empty room', (tester) async {
    final repo = FakeRepository()..history.complete([]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          communityRepositoryProvider.overrideWithValue(repo),
          ensureRoomSocketProvider.overrideWithValue(() async => FakeRoomSocket()),
          currentUserProvider.overrideWithValue(me),
          isOnlineProvider.overrideWithValue(const AsyncData(false)),
        ],
        child: MaterialApp(
          theme: buildChummeTheme(),
          home: const ChatRoomScreen(roomId: 'r1', roomName: ''),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No messages yet'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('No internet connection — messages can’t be sent'), findsOneWidget);
  });
}
