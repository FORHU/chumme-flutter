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
import 'package:chumme/features/community/widgets/klipy_message_bubble.dart';
import 'package:chumme/features/community/widgets/posts/posts_feed.dart';
import 'package:chumme/features/community/widgets/video_message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

  /// Opens the room. Everything in it is the feed: there are no tabs.
  Future<void> pumpChat(WidgetTester tester, Widget widget) async {
    await tester.pumpWidget(widget);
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

  /// Text on screen, plain or rich (text posts and captions are rich).
  Finder seen(String text) => find.textContaining(text, findRichText: true);

  testWidgets('shows history as posts, then posts once the room is joined', (tester) async {
    final repo = FakeRepository();
    final socket = FakeRoomSocket(connected: true);

    await tester.pumpWidget(app(repo: repo, socket: socket));
    expect(find.byType(PostsFeedSkeleton), findsOneWidget);
    expect(find.text('Connecting...'), findsOneWidget);

    repo.history.complete([fromJiwoo('a', 'annyeong')]);
    await tester.pumpAndSettle();
    expect(seen('annyeong'), findsOneWidget);
    expect(find.text('jiwoo'), findsOneWidget);
    expect(find.text('Add a comment...'), findsOneWidget);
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
    expect(seen('hello'), findsOneWidget, reason: 'what you type is a post');
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    final sent = socket.emitted.last;
    expect(sent.$1, 'send_message_to_room');
    expect((sent.$2! as Map)['parentMessageId'], isNull);
  });

  testWidgets('empty room', (tester) async {
    final repo = FakeRepository()..history.complete([]);
    await tester.pumpWidget(app(repo: repo, socket: FakeRoomSocket(), online: false, roomName: ''));
    await tester.pumpAndSettle();
    expect(find.text('No posts yet'), findsOneWidget);
    expect(find.text('Room'), findsOneWidget);
    expect(find.text('No internet connection — messages can’t be sent'), findsOneWidget);
  });

  group('a post and its comments', () {
    testWidgets('tapping a post opens it with its comments below', (tester) async {
      final (repo, _) = await openRoom(tester, [fromJiwoo('p1', 'Tour update', replies: 1)]);
      repo.onThread = (_) async => [
        RoomMessage(
          id: 'c1',
          content: 'See you there',
          createdAt: DateTime(2026),
          author: const MessageAuthor(id: 'u3', username: 'mina'),
          authorId: 'u3',
        ),
      ];

      await tester.tap(find.text('View 1 comment'));
      await tester.pumpAndSettle();

      expect(find.text('Post'), findsOneWidget);
      expect(repo.calls, contains('thread p1'));
      expect(seen('See you there'), findsOneWidget);
      expect(find.text('Add a comment for jiwoo...'), findsOneWidget);
      // Instagram's quick emoji row.
      expect(find.bySemanticsLabel('Add 🔥'), findsOneWidget);
    });

    testWidgets('a comment goes out under its post; Reply mentions the commenter', (tester) async {
      final (repo, socket) = await openRoom(tester, [fromJiwoo('p1', 'Tour update', replies: 1)]);
      repo.onThread = (_) async => [
        RoomMessage(
          id: 'c1',
          content: 'See you there',
          createdAt: DateTime(2026),
          author: const MessageAuthor(id: 'u3', username: 'mina'),
          authorId: 'u3',
        ),
      ];
      await tester.tap(find.text('View 1 comment'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Reply'));
      await tester.pump();
      final field = find.byType(TextField);
      expect(tester.widget<TextField>(field).controller!.text, '@mina ');

      await tester.enterText(field, '@mina same!');
      await tester.pump();
      await tester.tap(find.byTooltip('Post comment'));
      await tester.pumpAndSettle();

      final sent = socket.emitted.lastWhere((e) => e.$1 == 'send_message_to_room').$2! as Map;
      expect(sent['parentMessageId'], 'p1');
      expect(sent['message'], '@mina same!');
      expect(seen('@mina same!'), findsOneWidget);
    });

    testWidgets('a live comment counts on the post without joining the feed', (tester) async {
      final (_, socket) = await openRoom(tester, [fromJiwoo('p1', 'Tour update')]);
      socket.fire('send_message_to_room', {
        'id': 'c9',
        'room_id': 'r1',
        'content': 'first!',
        'authorId': 'u3',
        'parentMessageId': 'p1',
      });
      await tester.pump();
      expect(find.text('View 1 comment'), findsOneWidget);
      expect(seen('first!'), findsNothing);
    });
  });

  group('voice comments', () {
    Finder mic() => find.byTooltip('Record voice message');
    Finder stop() => find.byTooltip('Stop recording');
    Iterable<Map<Object?, Object?>> sentBy(FakeRoomSocket socket) => socket.emitted
        .where((e) => e.$1 == 'send_message_to_room')
        .map((e) => e.$2! as Map<Object?, Object?>);

    final fromMina = RoomMessage(
      id: 'c1',
      content: 'Voice Message',
      createdAt: DateTime(2026),
      author: const MessageAuthor(id: 'u3', username: 'mina'),
      authorId: 'u3',
      voiceNote: const VoiceNote(duration: 4, audioUrl: 'https://cdn/c1.m4a'),
    );

    /// Opens a post with [comments] under it.
    Future<FakeRoomSocket> openPost(
      WidgetTester tester, {
      List<RoomMessage> comments = const [],
      FakeVoicePlayer? player,
      FakeVoiceRecorder? recorder,
      FakeFileUploadRepository? uploads,
      String communityAdminId = '',
    }) async {
      final (repo, socket) = await openRoom(
        tester,
        [fromJiwoo('p1', 'Tour update', replies: 1)],
        player: player,
        recorder: recorder,
        uploads: uploads,
        communityAdminId: communityAdminId,
      );
      repo.onThread = (_) async => comments;
      await tester.tap(find.text('View 1 comment'));
      await tester.pumpAndSettle();
      return socket;
    }

    Future<void> record(WidgetTester tester) async {
      await tester.tap(mic());
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(stop());
      await tester.pump(voiceNoteMinDuration);
      await tester.pumpAndSettle();
    }

    testWidgets('the mic records a comment and sends it under the post', (tester) async {
      final uploads = FakeFileUploadRepository();
      final socket = await openPost(tester, uploads: uploads);

      await tester.tap(mic());
      await tester.pump();
      expect(find.text('Recording... 7s'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Add 🔥'),
        findsNothing,
        reason: 'an emoji would swap the stop button for send',
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(stop());
      await tester.pump(voiceNoteMinDuration);
      await tester.pumpAndSettle();

      expect(uploads.uploads.single.category, 'recordings');
      final sent = sentBy(socket).single;
      expect(sent['parentMessageId'], 'p1');
      expect(sent['voiceMessageId'], 'file-1');
      expect(sent['duration'], 2);
      expect(find.byIcon(PhosphorIconsFill.play), findsOneWidget, reason: 'the comment plays');
      expect(seen('Voice Message'), findsNothing);
      expect(mic(), findsOneWidget);
    });

    testWidgets('someone’s voice comment plays, with no placeholder text or Translate', (
      tester,
    ) async {
      final player = FakeVoicePlayer();
      await openPost(tester, comments: [fromMina], player: player);

      expect(seen('Voice Message'), findsNothing);
      expect(find.text('Translate'), findsNothing);
      await tester.tap(find.byIcon(PhosphorIconsFill.play));
      await tester.pump();
      expect(player.log, ['pause', 'load https://cdn/c1.m4a', 'play']);

      // Leaving the post stops it.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(player.log.last, 'pause');
    });

    testWidgets('Reply can be answered by voice, and says who it answers', (tester) async {
      final socket = await openPost(tester, comments: [fromMina]);
      await tester.tap(find.text('Reply'));
      await tester.pump();
      expect(find.byTooltip('Post comment'), findsNothing, reason: 'only the mention so far');

      await record(tester);

      final sent = sentBy(socket).single;
      expect(sent['message'], '@mina');
      expect(sent['voiceMessageId'], 'file-1');
      expect(seen('@mina'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    });

    testWidgets('typing swaps the mic for send', (tester) async {
      await openPost(tester);
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.pump();
      expect(mic(), findsNothing);
      expect(find.byTooltip('Post comment'), findsOneWidget);
    });

    testWidgets('the admin gets 30 seconds', (tester) async {
      await openPost(tester, communityAdminId: 'me');
      await tester.tap(mic());
      await tester.pump();
      expect(find.text('Recording... 30s'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    });

    testWidgets('leaving the post mid-take abandons it, posting nothing', (tester) async {
      final recorder = FakeVoiceRecorder();
      final socket = await openPost(tester, recorder: recorder);
      await tester.tap(mic());
      await tester.pump();

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(recorder.log, ['start', 'cancel']);
      expect(stop(), findsNothing, reason: 'the room’s own box must not pick the take up');

      await tester.pump(communityMemberVoiceMaxDuration * 2);
      expect(sentBy(socket), isEmpty);
    });

    testWidgets('a take can still be stopped after the socket drops', (tester) async {
      final socket = await openPost(tester);
      await tester.tap(mic());
      await tester.pump(const Duration(seconds: 1));
      socket.serverDisconnect();
      await tester.pump();

      await tester.tap(stop());
      await tester.pump(voiceNoteMinDuration);
      await tester.pumpAndSettle();
      expect(stop(), findsNothing);
      expect(sentBy(socket), isEmpty);
      expect(find.textContaining('You went offline before'), findsOneWidget);
    });

    testWidgets('a failed upload is reported and leaves no comment', (tester) async {
      final uploads = FakeFileUploadRepository()
        ..answer = () async => throw ApiException(message: 'Too big', kind: ApiErrorKind.server);
      final socket = await openPost(tester, uploads: uploads);

      await record(tester);

      expect(find.text('Could not send voice message: Too big'), findsOneWidget);
      expect(sentBy(socket), isEmpty);
      expect(find.byIcon(PhosphorIconsFill.play), findsNothing);
    });
  });

  group('likes', () {
    Map<Object?, Object?> lastReaction(FakeRoomSocket socket) =>
        socket.emitted.lastWhere((e) => e.$1 == 'toggle_message_reaction').$2! as Map;

    testWidgets('the heart likes a post, and tapping it again takes the like off', (tester) async {
      final (_, socket) = await openRoom(tester, [fromJiwoo('a', 'annyeong')]);

      await tester.tap(find.bySemanticsLabel('Like'));
      await tester.pump();
      expect(lastReaction(socket), {'room_id': 'r1', 'messageId': 'a', 'emoji': '❤️'});
      expect(find.bySemanticsLabel('Unlike, 1'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Unlike, 1'));
      await tester.pump();
      expect(find.bySemanticsLabel('Like'), findsOneWidget);
      expect(socket.emitted.where((e) => e.$1 == 'toggle_message_reaction'), hasLength(2));
    });
  });

  group('post options', () {
    Future<void> openOptions(WidgetTester tester, int index) async {
      await tester.tap(find.byTooltip('Post options').at(index));
      await tester.pumpAndSettle();
    }

    testWidgets('someone else’s post offers Report and their profile; yours offers Delete', (
      tester,
    ) async {
      await openRoom(tester, [
        fromJiwoo('a', 'buy followers'),
        RoomMessage(id: 'b', content: 'my own words', createdAt: DateTime(2026), authorId: 'me'),
      ]);

      // Newest first: ours, then jiwoo's.
      await openOptions(tester, 0);
      expect(find.text('Report'), findsNothing);
      expect(find.text('View profile'), findsNothing);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Pin to top'), findsNothing, reason: 'members can’t pin');
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await openOptions(tester, 1);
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

    testWidgets('deleting your own post asks first, then removes it', (tester) async {
      final (repo, _) = await openRoom(tester, [
        RoomMessage(id: 'a', content: 'my own words', createdAt: DateTime(2026), authorId: 'me'),
      ]);

      await openOptions(tester, 0);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete message?'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(seen('my own words'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('delete message')), isEmpty);

      await openOptions(tester, 0);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('delete message a'));
      expect(seen('my own words'), findsNothing);
    });

    testWidgets('a delete the server refuses is shown and leaves the post', (tester) async {
      final (repo, _) = await openRoom(tester, [
        RoomMessage(id: 'a', content: 'my own words', createdAt: DateTime(2026), authorId: 'me'),
      ]);
      repo.onDeleteMessage = (_) async => throw ApiException(
        message: 'You can only delete your own messages',
        kind: ApiErrorKind.server,
      );

      await openOptions(tester, 0);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text('You can only delete your own messages'), findsOneWidget);
      expect(seen('my own words'), findsOneWidget);
    });

    testWidgets('the admin pins a post to the top for everyone, and unpins it', (tester) async {
      final (_, socket) = await openRoom(tester, [
        fromJiwoo('a', 'Rehearsal at 8'),
      ], communityAdminId: 'me');

      await openOptions(tester, 0);
      await tester.tap(find.text('Pin to top'));
      await tester.pumpAndSettle();
      expect(socket.emitted.last.$1, 'set_message_pinned');
      expect(find.text('Pinned message'), findsOneWidget);
      expect(find.textContaining('Pinned ·'), findsOneWidget, reason: 'on the post’s header');

      await tester.tap(find.byTooltip('Unpin message'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Unpin'));
      await tester.pumpAndSettle();
      expect(find.text('Pinned message'), findsNothing);
    });

    testWidgets('pins the server sends show for members too', (tester) async {
      final (_, socket) = await openRoom(tester, [fromJiwoo('a', 'Rehearsal at 8')]);
      socket.fire('room_pins_updated', {
        'room_id': 'r1',
        'pins': [
          {
            'id': 'a',
            'content': 'Rehearsal at 8',
            'createdAt': '2026-10-14T09:05:00Z',
            'pinnedAt': '2026-10-14T10:00:00Z',
            'author': {'id': 'u2', 'username': 'jiwoo'},
          },
        ],
      });
      await tester.pump();
      expect(find.text('Pinned message'), findsOneWidget);
      expect(find.byTooltip('Unpin message'), findsNothing, reason: 'only the admin unpins');
    });
  });

  testWidgets('tapping the poster’s name opens their profile', (tester) async {
    await openRoom(tester, [fromJiwoo('a', 'annyeong')]);
    await tester.tap(find.text('jiwoo'));
    await tester.pumpAndSettle();
    expect(find.text('opened /user?userId=u2&username=jiwoo'), findsOneWidget);
  });

  testWidgets('Translate under someone else’s post, then hide it', (tester) async {
    // Tall enough for all three posts at once.
    tester.view.physicalSize = const Size(800, 4800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final (repo, _) = await openRoom(tester, [
      fromJiwoo('b', '😂😂'),
      RoomMessage(id: 'c', content: 'my own words', createdAt: DateTime(2026), authorId: 'me'),
      fromJiwoo('a', '안녕하세요 여러분'),
    ]);
    expect(find.text('Translate'), findsOneWidget, reason: 'not on emoji or own posts');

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

    testWidgets('a GIF post shows as the image, with no caption or Translate', (tester) async {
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
      expect(find.byType(KlipyMessageBubble), findsOneWidget);
      expect(find.text('Translate'), findsNothing);
    });
  });

  group('photo posts', () {
    testWidgets('only the admin gets the photo button', (tester) async {
      await openRoom(tester, const []);
      expect(find.byTooltip('Share a photo'), findsNothing);

      await openRoom(tester, const [], communityAdminId: 'me');
      expect(find.byTooltip('Share a photo'), findsOneWidget);
    });

    testWidgets('a photo post from history shows the photo and its caption', (tester) async {
      // Not openRoom: the photo's loading pulse never settles in a test.
      final repo = FakeRepository()
        ..history.complete([
          RoomMessage.fromJson({
            'id': 'ph1',
            'content': 'Soundcheck done',
            'createdAt': '2026-10-14T09:05:00Z',
            'author': {'id': 'u2', 'username': 'jiwoo'},
            'imageNote': {
              'imageUrl': 'https://cdn.test/images/u2/a.jpg',
              'width': 1080,
              'height': 1350,
            },
          }),
        ]);
      await tester.pumpWidget(app(repo: repo, socket: FakeRoomSocket(connected: true)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.bySemanticsLabel(RegExp('Photo')), findsWidgets);
      expect(seen('Soundcheck done'), findsOneWidget);
    });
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
}
