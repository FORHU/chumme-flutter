import 'package:chumme/app/router.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/network/connectivity.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/providers/chat_language_provider.dart';
import 'package:chumme/features/community/providers/voice_playback.dart';
import 'package:chumme/features/community/screens/chat_room_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'fake_repository.dart';
import 'fake_room_socket.dart';
import 'fake_voice_player.dart';

void main() {
  const me = AppUser(id: 'me', email: 'me@x.y', username: 'me', name: 'Me');
  const jiwoo = MessageAuthor(id: 'u2', username: 'jiwoo');

  RoomMessage fromJiwoo(String id, String content, {int replies = 0, VoiceNote? voice}) =>
      RoomMessage(
        id: id,
        content: content,
        createdAt: DateTime(2026, 10, 14, 9, 5),
        author: jiwoo,
        authorId: 'u2',
        replyCount: replies,
        voiceNote: voice,
      );

  Widget app({
    required FakeRepository repo,
    required FakeRoomSocket socket,
    bool online = true,
    String roomName = 'BTS Army',
    FakeVoicePlayer? player,
    InMemoryChatLanguageStorage? languages,
  }) => ProviderScope(
    overrides: [
      communityRepositoryProvider.overrideWithValue(repo),
      ensureRoomSocketProvider.overrideWithValue(() async => socket),
      currentUserProvider.overrideWithValue(me),
      isOnlineProvider.overrideWithValue(AsyncData(online)),
      chatLanguageStorageProvider.overrideWithValue(languages ?? InMemoryChatLanguageStorage()),
      voicePlayerFactoryProvider.overrideWithValue(() => player ?? FakeVoicePlayer()),
    ],
    child: MaterialApp.router(
      theme: buildChummeTheme(),
      // Profile and report are stand-ins that print where they were opened with.
      routerConfig: GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => ChatRoomScreen(roomId: 'r1', roomName: roomName),
          ),
          GoRoute(path: Routes.user, builder: (_, s) => Text('opened ${s.uri}')),
          GoRoute(path: Routes.report, builder: (_, s) => Text('opened ${s.uri}')),
        ],
      ),
    ),
  );

  /// Opens the room with [history] loaded and the join acked.
  Future<(FakeRepository, FakeRoomSocket)> openRoom(
    WidgetTester tester,
    List<RoomMessage> history, {
    FakeVoicePlayer? player,
    InMemoryChatLanguageStorage? languages,
  }) async {
    final repo = FakeRepository()..history.complete(history);
    final socket = FakeRoomSocket(connected: true);
    await tester.pumpWidget(app(repo: repo, socket: socket, player: player, languages: languages));
    await tester.pumpAndSettle();
    socket.fire('join_room_success', {'room_id': 'r1'});
    await tester.pump();
    return (repo, socket);
  }

  Finder sendButton() =>
      find.ancestor(of: find.byTooltip('Send message'), matching: find.byType(IconButton));

  testWidgets('shows history, then sends once the room is joined', (tester) async {
    final repo = FakeRepository();
    final socket = FakeRoomSocket(connected: true);

    await tester.pumpWidget(app(repo: repo, socket: socket));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Connecting...'), findsOneWidget);

    repo.history.complete([fromJiwoo('a', 'annyeong')]);
    await tester.pumpAndSettle();
    expect(find.text('annyeong'), findsOneWidget);
    expect(find.text('jiwoo'), findsOneWidget);
    expect(find.text('09:05'), findsOneWidget);
    // Connected, but the server hasn't acked the join yet.
    expect(find.text('Joining room… messages can’t be sent yet'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();
    expect(tester.widget<IconButton>(sendButton()).onPressed, isNull, reason: 'not joined yet');

    socket.fire('join_room_success', {'room_id': 'r1'});
    socket.fire('circle_presence_update', {
      'id': 'r1',
      'allUsers': [1, 2],
    });
    await tester.pump();
    expect(find.text('2 members online'), findsOneWidget);
    expect(find.textContaining('can’t be sent'), findsNothing);

    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    expect(find.text('hello'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(socket.emitted.last.$1, 'send_message_to_room');
  });

  testWidgets('empty room', (tester) async {
    final repo = FakeRepository()..history.complete([]);
    await tester.pumpWidget(app(repo: repo, socket: FakeRoomSocket(), online: false, roomName: ''));
    await tester.pumpAndSettle();
    expect(find.text('No messages yet'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('No internet connection — messages can’t be sent'), findsOneWidget);
  });

  testWidgets('long-press, Reply, and the next send quotes the message', (tester) async {
    final (_, socket) = await openRoom(tester, [fromJiwoo('a', 'annyeong')]);

    await tester.longPress(find.text('annyeong'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();
    expect(find.text('Replying to jiwoo'), findsOneWidget);

    // Backing out of a reply.
    await tester.tap(find.byTooltip('Cancel reply'));
    await tester.pump();
    expect(find.text('Replying to jiwoo'), findsNothing);

    await tester.longPress(find.text('annyeong'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'hi!');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    expect(find.text('Replying to jiwoo'), findsNothing);
    expect((socket.emitted.last.$2! as Map)['parentMessageId'], 'a');
    // The new bubble quotes the original.
    expect(find.text('annyeong'), findsNWidgets(2));
  });

  testWidgets('someone else’s message offers Report; yours doesn’t', (tester) async {
    await openRoom(tester, [
      fromJiwoo('a', 'buy followers'),
      RoomMessage(id: 'b', content: 'my own words', createdAt: DateTime(2026), authorId: 'me'),
    ]);

    await tester.longPress(find.text('my own words'));
    await tester.pumpAndSettle();
    expect(find.text('Report'), findsNothing);
    expect(find.text('View profile'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('buy followers'));
    await tester.pumpAndSettle();
    expect(find.text('View profile'), findsOneWidget);
    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'opened /report?targetType=message&targetId=a&userId=u2&username=jiwoo'
        '&preview=buy+followers',
      ),
      findsOneWidget,
    );
  });

  testWidgets('tapping the sender’s name opens their profile', (tester) async {
    await openRoom(tester, [fromJiwoo('a', 'annyeong')]);
    await tester.tap(find.text('jiwoo'));
    await tester.pumpAndSettle();
    expect(find.text('opened /user?userId=u2&username=jiwoo'), findsOneWidget);
  });

  testWidgets('pin from the menu shows the banner; unpinning asks first', (tester) async {
    await openRoom(tester, [fromJiwoo('a', 'Rehearsal at 8')]);

    await tester.longPress(find.text('Rehearsal at 8'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    expect(find.text('Pinned message'), findsOneWidget);
    expect(find.text('Pinned'), findsOneWidget, reason: 'tag under the bubble');

    await tester.tap(find.byTooltip('Unpin message'));
    await tester.pumpAndSettle();
    expect(find.text('Unpin message?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Pinned message'), findsOneWidget);

    await tester.tap(find.byTooltip('Unpin message'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Unpin'));
    await tester.pumpAndSettle();
    expect(find.text('Pinned message'), findsNothing);
    expect(find.text('Pinned'), findsNothing);
  });

  testWidgets('Translate under someone else’s message, then hide it', (tester) async {
    final (repo, _) = await openRoom(tester, [
      fromJiwoo('a', '안녕하세요 여러분'),
      fromJiwoo('b', '😂😂'),
      RoomMessage(id: 'c', content: 'my own words', createdAt: DateTime(2026), authorId: 'me'),
    ]);
    expect(find.text('Translate'), findsOneWidget, reason: 'not on emoji or own messages');

    await tester.tap(find.text('Translate'));
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'translate a en');
    expect(find.text('[en]'), findsOneWidget);
    expect(find.text('Translated from another language'), findsOneWidget);

    await tester.tap(find.text('Hide'));
    await tester.pump();
    expect(find.text('[en]'), findsNothing);
    await tester.tap(find.text('Show translation'));
    await tester.pump();
    expect(find.text('[en]'), findsOneWidget);
  });

  testWidgets('picking a language saves it and shows it on the header badge', (tester) async {
    final languages = InMemoryChatLanguageStorage();
    await openRoom(tester, [fromJiwoo('a', 'hola a todos')], languages: languages);
    expect(find.text('EN'), findsOneWidget);

    // Close backs out without saving.
    await tester.tap(find.byTooltip('Translation language, English'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(languages.saved, isNull);

    await tester.tap(find.byTooltip('Translation language, English'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Search languages'), 'espa');
    await tester.pump();
    await tester.tap(find.text('Español'));
    await tester.pump();
    await tester.tap(find.text('Translate to Spanish'));
    await tester.pumpAndSettle();

    expect(find.text('ES'), findsOneWidget);
    expect(languages.saved, 'es');
  });

  testWidgets('a voice note plays and pauses', (tester) async {
    final player = FakeVoicePlayer();
    await openRoom(tester, [
      fromJiwoo('v', '', voice: const VoiceNote(duration: 4, audioUrl: 'https://cdn/v.m4a')),
    ], player: player);
    expect(find.text('0:04'), findsOneWidget);

    await tester.tap(find.byIcon(PhosphorIconsFill.play));
    await tester.pump();
    expect(player.log, ['pause', 'load https://cdn/v.m4a', 'play']);
    expect(find.byIcon(PhosphorIconsFill.pause), findsOneWidget);

    player.tick(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('0:01'), findsOneWidget, reason: 'counts up while playing');

    await tester.tap(find.byIcon(PhosphorIconsFill.pause));
    await tester.pump();
    expect(player.log.last, 'pause');
    expect(find.byIcon(PhosphorIconsFill.play), findsOneWidget);
  });

  testWidgets('switching tabs pauses the voice note', (tester) async {
    final player = FakeVoicePlayer();
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    final repo = FakeRepository()
      ..history.complete([
        fromJiwoo('v', '', voice: const VoiceNote(duration: 4, audioUrl: 'https://cdn/v.m4a')),
      ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          communityRepositoryProvider.overrideWithValue(repo),
          ensureRoomSocketProvider.overrideWithValue(() async => FakeRoomSocket(connected: true)),
          currentUserProvider.overrideWithValue(me),
          isOnlineProvider.overrideWithValue(const AsyncData(true)),
          chatLanguageStorageProvider.overrideWithValue(InMemoryChatLanguageStorage()),
          voicePlayerFactoryProvider.overrideWithValue(() => player),
        ],
        child: MaterialApp(
          theme: buildChummeTheme(),
          // What go_router's StatefulShellRoute does to the tabs not showing.
          home: ValueListenableBuilder(
            valueListenable: visible,
            builder: (_, on, child) => TickerMode(enabled: on, child: child!),
            child: const ChatRoomScreen(roomId: 'r1', roomName: 'BTS Army'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(PhosphorIconsFill.play));
    await tester.pump();
    expect(player.log.last, 'play');

    visible.value = false;
    await tester.pump();
    expect(player.log.last, 'pause');
  });

  testWidgets('a voice note without audio can’t be played', (tester) async {
    await openRoom(tester, [fromJiwoo('v', '', voice: const VoiceNote(duration: 2))]);
    final button = find.ancestor(
      of: find.byIcon(PhosphorIconsFill.play),
      matching: find.byType(InkWell),
    );
    expect(tester.widget<InkWell>(button).onTap, isNull);
  });

  testWidgets('"N replies" opens the thread; long-press there replies', (tester) async {
    final (repo, _) = await openRoom(tester, [fromJiwoo('a', 'who’s going?', replies: 2)]);
    repo.onThread = (_) async => [
      RoomMessage(id: 'r1', content: 'me!', createdAt: DateTime(2026), authorId: 'u3'),
      RoomMessage(id: 'r2', content: 'count me in', createdAt: DateTime(2026), authorId: 'me'),
    ];

    await tester.tap(find.text('2 replies'));
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'thread a');
    expect(find.text('me!'), findsOneWidget);
    expect(find.text('count me in'), findsOneWidget);

    await tester.longPress(find.text('me!'));
    await tester.pumpAndSettle();
    expect(find.text('count me in'), findsNothing, reason: 'the sheet closed');
    expect(find.text('Replying to message'), findsOneWidget);
    expect(find.text('me!'), findsOneWidget, reason: 'quoted in the reply preview');
  });
}
