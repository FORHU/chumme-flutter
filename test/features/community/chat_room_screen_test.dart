import 'dart:io';

import 'package:chumme/ds/debouncer.dart';
import 'package:chumme/app/router.dart';
import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/files/device_files.dart';
import 'package:chumme/core/files/file_upload_repository.dart';
import 'package:chumme/core/network/connectivity.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/chat_limits.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/klipy_repository.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/providers/chat_language_provider.dart';
import 'package:chumme/features/community/providers/voice_playback.dart';
import 'package:chumme/features/community/providers/voice_recording.dart';
import 'package:chumme/features/community/screens/chat_room_screen.dart';
import 'package:chumme/features/community/widgets/chat_message_list_skeleton.dart';
import 'package:chumme/features/community/widgets/emoji_reaction_picker.dart';
import 'package:chumme/features/community/widgets/klipy_message_bubble.dart';
import 'package:chumme/features/community/widgets/video_message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../support/fake_http.dart';
import 'fake_repository.dart';
import 'fake_room_socket.dart';
import 'fake_video_picker.dart';
import 'fake_voice_player.dart';
import 'fake_voice_recorder.dart';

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
    FakeVoiceRecorder? recorder,
    FakeFileUploadRepository? uploads,
    FakeVideoPicker? videoPicker,
    String communityAdminId = '',
    KlipyRepository? klipy,
  }) => ProviderScope(
    key: UniqueKey(),
    overrides: [
      if (klipy != null) klipyRepositoryProvider.overrideWithValue(klipy),
      voiceRecorderFactoryProvider.overrideWithValue(() => recorder ?? FakeVoiceRecorder()),
      fileUploadRepositoryProvider.overrideWithValue(uploads ?? FakeFileUploadRepository()),
      videoPickerDeviceProvider.overrideWithValue(videoPicker ?? FakeVideoPicker()),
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
            builder: (_, _) => ChatRoomScreen(
              roomId: 'r1',
              roomName: roomName,
              communityAdminId: communityAdminId,
            ),
          ),
          GoRoute(path: Routes.user, builder: (_, s) => Text('opened ${s.uri}')),
          GoRoute(path: Routes.report, builder: (_, s) => Text('opened ${s.uri}')),
        ],
      ),
    ),
  );

  Future<void> pumpChat(WidgetTester tester, Widget widget) async {
    await tester.pumpWidget(widget);
    await tester.tap(find.widgetWithText(TextButton, 'Chat'));
    await tester.pump();
  }

  /// Opens the room with [history] loaded and the join acked.
  Future<(FakeRepository, FakeRoomSocket)> openRoom(
    WidgetTester tester,
    List<RoomMessage> history, {
    FakeVoicePlayer? player,
    InMemoryChatLanguageStorage? languages,
    FakeVoiceRecorder? recorder,
    FakeFileUploadRepository? uploads,
    FakeVideoPicker? videoPicker,
    String communityAdminId = '',
    KlipyRepository? klipy,
  }) async {
    final repo = FakeRepository()..history.complete(history);
    final socket = FakeRoomSocket(connected: true);
    await pumpChat(
      tester,
      app(
        repo: repo,
        socket: socket,
        player: player,
        languages: languages,
        recorder: recorder,
        uploads: uploads,
        videoPicker: videoPicker,
        communityAdminId: communityAdminId,
        klipy: klipy,
      ),
    );
    await tester.pumpAndSettle();
    socket.fire('join_room_success', {
      'room_id': 'r1',
      'mediaLimits': {'isAdmin': communityAdminId == 'me'},
    });
    await tester.pump();
    return (repo, socket);
  }

  Finder sendButton() =>
      find.ancestor(of: find.byTooltip('Send message'), matching: find.byType(IconButton));

  testWidgets('room opens on owner posts and tapping a post opens comments', (tester) async {
    final post = RoomMessage(
      id: 'p1',
      content: 'Tour update',
      createdAt: DateTime(2026),
      isPost: true,
      author: jiwoo,
      authorId: 'u2',
      replyCount: 1,
    );
    final repo = FakeRepository()
      ..history.complete([])
      ..posts = [post];
    repo.onThread = (_) async => [fromJiwoo('c1', 'See you there')];
    await tester.pumpWidget(app(repo: repo, socket: FakeRoomSocket(connected: true)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tour update', findRichText: true), findsOneWidget);
    expect(find.byTooltip('Send message'), findsNothing);
    await tester.tap(find.text('View 1 comment'));
    await tester.pumpAndSettle();
    expect(find.textContaining('See you there', findRichText: true), findsOneWidget);
    expect(find.text('Comments'), findsOneWidget);
    expect(repo.calls, contains('thread p1'));
  });

  testWidgets('member cannot pin a chat message', (tester) async {
    await openRoom(tester, [fromJiwoo('a', 'Hello')]);
    await tester.longPress(find.text('Hello'));
    await tester.pumpAndSettle();
    expect(find.text('Pin'), findsNothing);
  });

  testWidgets('owner can publish a caption from the feed', (tester) async {
    final repo = FakeRepository()..history.complete([]);
    final socket = FakeRoomSocket(connected: true);
    await tester.pumpWidget(app(repo: repo, socket: socket));
    await tester.pumpAndSettle();
    socket.fire('join_room_success', {
      'room_id': 'r1',
      'mediaLimits': {'isAdmin': true},
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create post'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Doors open at 7');
    await tester.tap(find.text('Share'));
    await tester.pump();
    expect(socket.emitted.last.$1, 'send_message_to_room');
    expect((socket.emitted.last.$2 as Map)['isPost'], isTrue);
  });

  testWidgets('shows history, then sends once the room is joined', (tester) async {
    final repo = FakeRepository();
    final socket = FakeRoomSocket(connected: true);

    await pumpChat(tester, app(repo: repo, socket: socket));
    expect(find.byType(ChatMessageListSkeleton), findsOneWidget);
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
    await pumpChat(tester, app(repo: repo, socket: FakeRoomSocket(), online: false, roomName: ''));
    await tester.pumpAndSettle();
    expect(find.text('No messages yet'), findsOneWidget);
    expect(find.text('Chat'), findsNWidgets(2));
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

  group('reactions', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Map<Object?, Object?> lastReaction(FakeRoomSocket socket) =>
        socket.emitted.lastWhere((e) => e.$1 == 'toggle_message_reaction').$2! as Map;

    testWidgets('a quick reaction shows as a chip, and tapping the chip takes it off', (
      tester,
    ) async {
      final (_, socket) = await openRoom(tester, [fromJiwoo('a', 'annyeong')]);

      await tester.longPress(find.text('annyeong'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('React with 🔥'));
      await tester.pumpAndSettle();

      expect(lastReaction(socket), {'room_id': 'r1', 'messageId': 'a', 'emoji': '🔥'});
      final chip = find.bySemanticsLabel(RegExp(r'^🔥 1 person, including you'));
      expect(chip, findsOneWidget);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(chip, findsNothing);
      expect(socket.emitted.where((e) => e.$1 == 'toggle_message_reaction'), hasLength(2));
    });

    testWidgets('+ opens the full picker; the emoji picked becomes the reaction', (tester) async {
      final (_, socket) = await openRoom(tester, [fromJiwoo('a', 'annyeong')]);

      await tester.longPress(find.text('annyeong'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('More reactions'));
      await tester.pumpAndSettle();

      expect(find.byType(EmojiReactionPicker), findsOneWidget);
      expect(find.text('Reply'), findsNothing, reason: 'the menu closes first');
      // Opens on recents, which are empty on a fresh install.
      expect(find.text('Emojis you react with show up here'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.tag_faces));
      await tester.pumpAndSettle();
      await tester.tap(find.text('😀').first);
      await tester.pumpAndSettle();

      expect(find.byType(EmojiReactionPicker), findsNothing);
      expect(lastReaction(socket)['emoji'], '😀');
      expect(find.bySemanticsLabel(RegExp(r'^😀 1 person, including you')), findsOneWidget);
    });

    testWidgets('closing the picker reacts with nothing', (tester) async {
      final (_, socket) = await openRoom(tester, [fromJiwoo('a', 'annyeong')]);

      await tester.longPress(find.text('annyeong'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('More reactions'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byType(EmojiReactionPicker), findsNothing);
      expect(socket.emitted.where((e) => e.$1 == 'toggle_message_reaction'), isEmpty);
    });
  });

  group('GIFs and stickers', () {
    KlipyRepository klipy(FakeHttp http) =>
        KlipyRepository(http.dio(), appKey: 'k', customerId: () => 'me');

    Map<String, Object?> page(List<String> slugs) => {
      'result': true,
      'data': {
        'data': [
          for (final s in slugs)
            {
              'slug': s,
              'title': s,
              'file': {
                'md': {
                  'webp': {
                    'url': 'https://static.klipy.com/$s/md.webp',
                    'width': 320,
                    'height': 180,
                  },
                },
              },
            },
        ],
        'has_next': false,
      },
    };

    testWidgets('no KLIPY key in the build: no GIF button', (tester) async {
      await openRoom(tester, const []);
      expect(find.byTooltip('Send a GIF or sticker'), findsNothing);
    });

    testWidgets('pick a trending GIF, search stickers, send one', (tester) async {
      final http = FakeHttp({
        'GET api.klipy.com/api/v1/k/gifs/trending': reply(page(['wave'])),
        'GET api.klipy.com/api/v1/k/stickers/search': reply(page(['fighting'])),
        'POST api.klipy.com/api/v1/k/stickers/share/fighting': reply({'result': true}),
      });
      final (_, socket) = await openRoom(tester, const [], klipy: klipy(http));

      await tester.tap(find.byTooltip('Send a GIF or sticker'));
      await tester.pumpAndSettle();
      expect(find.text('Search KLIPY'), findsOneWidget, reason: 'KLIPY requires this placeholder');
      expect(find.text('Powered by KLIPY'), findsOneWidget);
      expect(find.bySemanticsLabel('Send gif: wave'), findsOneWidget);

      await tester.tap(find.text('Stickers'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'fighting');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(http.requests.last.uri.queryParameters['q'], 'fighting');

      await tester.tap(find.bySemanticsLabel('Send sticker: fighting'));
      await tester.pumpAndSettle();

      final sent = socket.emitted.lastWhere((e) => e.$1 == 'send_message_to_room').$2! as Map;
      expect(sent['message'], 'Sticker');
      expect((sent['attachment'] as Map)['slug'], 'fighting');
      // The bubble is the sticker, not the word "Sticker".
      expect(find.bySemanticsLabel(RegExp('Sticker: fighting')), findsOneWidget);
      expect(http.requests.any((r) => r.method == 'POST'), isTrue);
    });

    testWidgets('KLIPY down: the picker says so and offers a retry', (tester) async {
      final http = FakeHttp({});
      await openRoom(tester, const [], klipy: klipy(http));

      await tester.tap(find.byTooltip('Send a GIF or sticker'));
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t reach KLIPY. Check your connection.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('a GIF from history shows as the image, and quotes say "GIF"', (tester) async {
      await openRoom(tester, [
        RoomMessage.fromJson({
          'id': 'g1',
          'content': 'GIF',
          'createdAt': '2026-10-14T09:05:00Z',
          'author': {'id': 'u2', 'username': 'jiwoo'},
          'attachment': {
            'provider': 'klipy',
            'kind': 'gif',
            'slug': 'wave',
            'url': 'https://static.klipy.com/wave/md.webp',
            'width': 320,
            'height': 180,
            'title': 'wave',
          },
        }),
      ]);
      expect(find.bySemanticsLabel(RegExp('GIF: wave')), findsOneWidget);
      expect(find.text('Translate'), findsNothing);

      await tester.longPress(find.byType(KlipyMessageBubble));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      expect(find.text('Replying to jiwoo'), findsOneWidget);
      expect(find.text('GIF'), findsOneWidget);
    });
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
    expect(find.text('Delete'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('buy followers'));
    await tester.pumpAndSettle();
    expect(find.text('View profile'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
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

  testWidgets('deleting your own message asks first, then removes it', (tester) async {
    final (repo, _) = await openRoom(tester, [
      RoomMessage(id: 'a', content: 'my own words', createdAt: DateTime(2026), authorId: 'me'),
    ]);

    await tester.longPress(find.text('my own words'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete message?'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('my own words'), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('delete message')), isEmpty);

    await tester.longPress(find.text('my own words'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('delete message a'));
    expect(find.text('my own words'), findsNothing);
  });

  testWidgets('a delete the server refuses is shown and leaves the message', (tester) async {
    final (repo, _) = await openRoom(tester, [
      RoomMessage(id: 'a', content: 'my own words', createdAt: DateTime(2026), authorId: 'me'),
    ]);
    repo.onDeleteMessage = (_) async => throw ApiException(
      message: 'You can only delete your own messages',
      kind: ApiErrorKind.server,
    );

    await tester.longPress(find.text('my own words'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('You can only delete your own messages'), findsOneWidget);
    expect(find.text('my own words'), findsOneWidget);
  });

  testWidgets('tapping the sender’s name opens their profile', (tester) async {
    await openRoom(tester, [fromJiwoo('a', 'annyeong')]);
    await tester.tap(find.text('jiwoo'));
    await tester.pumpAndSettle();
    expect(find.text('opened /user?userId=u2&username=jiwoo'), findsOneWidget);
  });

  testWidgets('owner pin stays above the feed and chat; unpin removes it', (tester) async {
    await openRoom(tester, [fromJiwoo('a', 'Rehearsal at 8')], communityAdminId: 'me');

    await tester.longPress(find.text('Rehearsal at 8'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    expect(find.text('Pinned message'), findsOneWidget);
    expect(find.text('Pinned'), findsOneWidget, reason: 'tag under the bubble');

    await tester.tap(find.byTooltip('Unpin message'));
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
    await tester.pump(searchDebounce);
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
    await pumpChat(
      tester,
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

  group('recording a voice note', () {
    Finder mic() => find.byTooltip('Record voice message');
    Finder stop() => find.byTooltip('Stop recording');

    testWidgets('the mic records, uploads and sends', (tester) async {
      final recorder = FakeVoiceRecorder();
      final uploads = FakeFileUploadRepository();
      final (_, socket) = await openRoom(tester, const [], recorder: recorder, uploads: uploads);

      // Nothing typed: the mic stands in for send.
      expect(sendButton(), findsNothing);
      await tester.tap(mic());
      await tester.pump();
      expect(find.text('Recording... 7s'), findsOneWidget);
      expect(stop(), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).readOnly,
        isTrue,
        reason: 'typing would swap the stop button for send',
      );

      recorder.level(-30);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Recording... 5s'), findsOneWidget);

      await tester.tap(stop());
      await tester.pump(voiceNoteMinDuration);
      await tester.pumpAndSettle();

      expect(uploads.uploads.single.category, 'recordings');
      final sent = socket.emitted.where((e) => e.$1 == 'send_message_to_room').single.$2! as Map;
      expect(sent['voiceMessageId'], 'file-1');
      expect(sent['duration'], 2);
      expect((sent['waveform'] as List), hasLength(20));
      // The bubble shows, and the composer is back to normal.
      expect(find.byIcon(PhosphorIconsFill.play), findsOneWidget);
      expect(mic(), findsOneWidget);
      expect(find.text('Recording... 5s'), findsNothing);
    });

    testWidgets('the time limit sends the take on its own', (tester) async {
      final (_, socket) = await openRoom(tester, const []);

      await tester.tap(mic());
      await tester.pump();
      await tester.pump(communityMemberVoiceMaxDuration + const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      final sent = socket.emitted.where((e) => e.$1 == 'send_message_to_room').single.$2! as Map;
      expect(sent['duration'], communityMemberVoiceMaxDuration.inSeconds);
    });

    testWidgets('a refused microphone says so and records nothing', (tester) async {
      final recorder = FakeVoiceRecorder()..allowed = false;
      final (_, socket) = await openRoom(tester, const [], recorder: recorder);

      await tester.tap(mic());
      await tester.pump();

      expect(find.text('Microphone access is needed to record a voice message.'), findsOneWidget);
      expect(stop(), findsNothing);
      expect(socket.emitted.where((e) => e.$1 == 'send_message_to_room'), isEmpty);
    });

    testWidgets('a failed upload is reported and nothing is posted', (tester) async {
      final uploads = FakeFileUploadRepository()
        ..answer = () async => throw ApiException(message: 'Too big', kind: ApiErrorKind.server);
      final (_, socket) = await openRoom(tester, const [], uploads: uploads);

      await tester.tap(mic());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(stop());
      await tester.pump(voiceNoteMinDuration);
      await tester.pumpAndSettle();

      expect(find.text('Could not send voice message: Too big'), findsOneWidget);
      expect(socket.emitted.where((e) => e.$1 == 'send_message_to_room'), isEmpty);
      expect(find.byIcon(PhosphorIconsFill.play), findsNothing);
    });

    testWidgets('the mic is off until the room is joined', (tester) async {
      final repo = FakeRepository()..history.complete(const []);
      await pumpChat(tester, app(repo: repo, socket: FakeRoomSocket(connected: true)));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<IconButton>(find.widgetWithIcon(IconButton, PhosphorIconsRegular.microphone))
            .onPressed,
        isNull,
      );
    });

    testWidgets('typing swaps the mic for send', (tester) async {
      await openRoom(tester, const []);
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.pump();
      expect(mic(), findsNothing);
      expect(sendButton(), findsOneWidget);
    });

    testWidgets('leaving the tab mid-take abandons it', (tester) async {
      final recorder = FakeVoiceRecorder();
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      final repo = FakeRepository()..history.complete(const []);
      final socket = FakeRoomSocket(connected: true);
      await pumpChat(
        tester,
        ProviderScope(
          overrides: [
            voiceRecorderFactoryProvider.overrideWithValue(() => recorder),
            fileUploadRepositoryProvider.overrideWithValue(FakeFileUploadRepository()),
            communityRepositoryProvider.overrideWithValue(repo),
            ensureRoomSocketProvider.overrideWithValue(() async => socket),
            currentUserProvider.overrideWithValue(me),
            isOnlineProvider.overrideWithValue(const AsyncData(true)),
            chatLanguageStorageProvider.overrideWithValue(InMemoryChatLanguageStorage()),
            voicePlayerFactoryProvider.overrideWithValue(FakeVoicePlayer.new),
          ],
          child: MaterialApp(
            theme: buildChummeTheme(),
            home: ValueListenableBuilder(
              valueListenable: visible,
              builder: (_, on, child) => TickerMode(enabled: on, child: child!),
              child: const ChatRoomScreen(roomId: 'r1', roomName: 'BTS Army'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      socket.fire('join_room_success', {'room_id': 'r1'});
      await tester.pump();
      await tester.tap(mic());
      await tester.pump();
      expect(stop(), findsOneWidget);

      visible.value = false;
      await tester.pump();
      await tester.pump();

      expect(recorder.log, ['start', 'cancel']);
      // The time limit must not post a take for a room nobody is looking at.
      await tester.pump(const Duration(seconds: 10));
      expect(socket.emitted.where((e) => e.$1 == 'send_message_to_room'), isEmpty);
    });
  });

  group('community admin tools', () {
    Finder videoButton() => find.byTooltip('Upload video');
    Finder mic() => find.byTooltip('Record voice message');
    Finder stop() => find.byTooltip('Stop recording');

    testWidgets('only the Circle creator gets the badge and video button', (tester) async {
      await openRoom(tester, const []);
      expect(find.text('Admin'), findsNothing);
      expect(videoButton(), findsNothing);

      await openRoom(tester, const [], communityAdminId: 'me');
      expect(find.text('Admin'), findsOneWidget);
      expect(videoButton(), findsOneWidget);
    });

    testWidgets('the creator records voice for 30 seconds', (tester) async {
      await openRoom(tester, const [], recorder: FakeVoiceRecorder(), communityAdminId: 'me');

      await tester.tap(mic());
      await tester.pump();
      expect(find.text('Recording... 30s'), findsOneWidget);

      await tester.pump(const Duration(seconds: 23));
      expect(find.text('Recording... 7s'), findsOneWidget);

      await tester.tap(stop());
      await tester.pump(voiceNoteMinDuration);
      await tester.pumpAndSettle();
    });

    testWidgets('other members record voice for 7 seconds', (tester) async {
      await openRoom(tester, const [], recorder: FakeVoiceRecorder());

      await tester.tap(mic());
      await tester.pump();
      expect(find.text('Recording... 7s'), findsOneWidget);

      await tester.pump(const Duration(seconds: 6));
      expect(find.text('Recording... 1s'), findsOneWidget);

      await tester.tap(stop());
      await tester.pump(voiceNoteMinDuration);
      await tester.pumpAndSettle();
    });

    testWidgets('the creator picks and sends a video', (tester) async {
      final picker = FakeVideoPicker(
        result: PickedVideo(
          file: File('/tmp/clip.mp4'),
          contentType: 'video/mp4',
          duration: const Duration(seconds: 12),
        ),
      );
      final uploads = FakeFileUploadRepository()
        ..answer = () async =>
            const UploadedFile(id: 'video-1', fileUrl: 'https://cdn.test/videos/clip.mp4');
      final (_, socket) = await openRoom(
        tester,
        const [],
        videoPicker: picker,
        uploads: uploads,
        communityAdminId: 'me',
      );

      await tester.tap(videoButton());
      await tester.pumpAndSettle();

      expect(picker.calls, 1);
      expect(uploads.uploads.single.category, 'videos');
      final sent = socket.emitted.where((e) => e.$1 == 'send_message_to_room').single.$2! as Map;
      expect(sent['videoMessageId'], 'video-1');
      expect(sent['duration'], 12);
      expect(sent['message'], 'Video Message');
      expect(find.byType(VideoMessageBubble), findsOneWidget);
      expect(find.text('0:12'), findsOneWidget);
    });

    testWidgets('a refused video is reported and nothing is uploaded', (tester) async {
      final picker = FakeVideoPicker(error: const FormatException('Choose an MP4 video.'));
      final uploads = FakeFileUploadRepository();
      await openRoom(
        tester,
        const [],
        videoPicker: picker,
        uploads: uploads,
        communityAdminId: 'me',
      );

      await tester.tap(videoButton());
      await tester.pumpAndSettle();

      expect(find.text('Choose an MP4 video.'), findsOneWidget);
      expect(uploads.uploads, isEmpty);
    });

    testWidgets('a clip over 30 seconds asks first; cancelling uploads nothing', (tester) async {
      final picker = FakeVideoPicker(
        result: PickedVideo(
          file: File('/tmp/long.mp4'),
          contentType: 'video/mp4',
          duration: const Duration(seconds: 47, milliseconds: 200),
        ),
      );
      final uploads = FakeFileUploadRepository();
      await openRoom(
        tester,
        const [],
        videoPicker: picker,
        uploads: uploads,
        communityAdminId: 'me',
      );

      await tester.tap(videoButton());
      await tester.pumpAndSettle();

      expect(find.text('Send the first 30 seconds?'), findsOneWidget);
      expect(find.textContaining('This video is 0:48 long'), findsOneWidget);
      expect(find.textContaining('only its first 30 seconds will be sent'), findsOneWidget);
      expect(uploads.uploads, isEmpty);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Send the first 30 seconds?'), findsNothing);
      expect(uploads.uploads, isEmpty);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byIcon(PhosphorIconsRegular.videoCamera),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNotNull,
        reason: 'free to pick another',
      );
    });

    testWidgets('a clip over 30 seconds is sent once the trim is confirmed', (tester) async {
      final picker = FakeVideoPicker(
        result: PickedVideo(
          file: File('/tmp/long.mp4'),
          contentType: 'video/mp4',
          duration: const Duration(seconds: 47),
        ),
      );
      final uploads = FakeFileUploadRepository();
      await openRoom(
        tester,
        const [],
        videoPicker: picker,
        uploads: uploads,
        communityAdminId: 'me',
      );

      await tester.tap(videoButton());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send'));
      // Not pumpAndSettle: the bubble's spinner turns until the echo comes.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(uploads.uploads, hasLength(1));
      // The upload is the whole clip; the bubble waits for the server's cut.
      expect(find.text('Processing…'), findsOneWidget);
    });

    testWidgets('a clip just over the limit still reads as over it', (tester) async {
      final picker = FakeVideoPicker(
        result: PickedVideo(
          file: File('/tmp/long.mp4'),
          contentType: 'video/mp4',
          duration: const Duration(seconds: 30, milliseconds: 400),
        ),
      );
      await openRoom(tester, const [], videoPicker: picker, communityAdminId: 'me');

      await tester.tap(videoButton());
      await tester.pumpAndSettle();

      expect(find.textContaining('This video is 0:31 long'), findsOneWidget);
    });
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
