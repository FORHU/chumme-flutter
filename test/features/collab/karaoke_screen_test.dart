import 'package:chumme/app/router.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/tokens.dart';
import 'package:chumme/features/collab/data/lyrics_models.dart';
import 'package:chumme/features/collab/data/studio_events.dart';
import 'package:chumme/features/collab/data/studio_repository.dart';
import 'package:chumme/features/collab/providers/karaoke_controller.dart';
import 'package:chumme/features/collab/providers/karaoke_state.dart';
import 'package:chumme/features/collab/screens/lyrics_recording_screen.dart';
import 'package:chumme/features/collab/widgets/karaoke/karaoke_tour.dart';
import 'package:chumme/features/collab/widgets/karaoke/lyrics_stage.dart';
import 'package:chumme/features/collab/widgets/karaoke/session_status_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';
import 'karaoke_harness.dart';

/// A phone-sized screen with semantics on, and the tree taken down at the end
/// so the controller’s timers go with it.
void screenTest(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    tester.view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    try {
      await body(tester);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      semantics.dispose();
    }
  });
}

const _host = KaraokeArgs(studioId: 'room-1', songId: 'm1', keyPassword: 'ABC123');
const _guest = KaraokeArgs(studioId: 'room-1');

/// Every first-run tour already seen, so none opens over the test.
const _toursSeen = {
  '@chumme/tutorial/lyrics-recording/v2/host': true,
  '@chumme/tutorial/lyrics-recording/v2/singer': true,
  '@chumme/tutorial/lyrics-recording/v2/listener': true,
};

/// The karaoke screen, opened over `/` so it has somewhere to go back to.
class _Screen {
  _Screen(this.tester, this.args, {KaraokeFakes? fakes}) : fakes = fakes ?? KaraokeFakes();

  final WidgetTester tester;
  final KaraokeArgs args;
  final KaraokeFakes fakes;
  late final GoRouter router;

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(LyricsRecordingScreen)));
  KaraokeController get controller => container.read(karaokeControllerProvider(args).notifier);
  KaraokeState get state => container.read(karaokeControllerProvider(args));

  List<Object?> emitted(String event) => [
    for (final (name, data) in fakes.socket.emitted)
      if (name == event) data,
  ];

  /// Opens the screen. [joined] is the room’s answer to our join, unless null.
  Future<void> open({
    Map<String, Object?>? joined = const {},
    String? role,
    Map<String, Object> prefs = _toursSeen,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('root')),
        ),
        GoRoute(
          path: '/karaoke',
          builder: (_, _) => LyricsRecordingScreen(args: args),
        ),
        GoRoute(
          path: Routes.collab,
          builder: (_, _) => const Scaffold(body: Text('collab hub')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: fakes.overrides,
        child: MaterialApp.router(theme: buildChummeTheme(), routerConfig: router),
      ),
    );
    router.push('/karaoke').ignore();
    await settle();

    if (joined != null) {
      fakes.socket.fire('join_studio_success', {
        'studioId': args.studioId,
        'data': {'ownerId': args.startedHere ? 'me' : 'host', 'ownerName': 'Hana'},
        'users': [
          if (role != null) {'userId': 'me', 'name': 'Mina', 'role': role, 'isConnected': true},
        ],
        'state': 'IDLE',
        'queue': const <Object>[],
        'musicId': 'm1',
        ...joined,
      });
      await settle();
    }
  }

  /// Time moves, in steps small enough for every timer to fire in order.
  Future<void> settle([Duration time = const Duration(milliseconds: 600)]) async {
    for (
      var elapsed = Duration.zero;
      elapsed < time;
      elapsed += const Duration(milliseconds: 100)
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapLabel(String label) async {
    await tester.tap(find.bySemanticsLabel(label));
    await tester.pump();
  }

  /// The host’s record button through the whole countdown.
  Future<void> startTake() async {
    await tapLabel('Start recording');
    await settle(const Duration(milliseconds: 4200));
  }
}

void main() {
  group('the stage', () {
    screenTest('the host sees the song, the lyrics and their controls', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();

      expect(find.text('Song m1'), findsOneWidget);
      expect(find.text('Artist'), findsOneWidget);
      expect(find.text('la'), findsOneWidget);
      expect(find.text('la la'), findsOneWidget);
      expect(find.text('LIVE 0'), findsOneWidget);
      expect(find.bySemanticsLabel('Start recording'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Retake')), findsOneWidget);
      expect(find.bySemanticsLabel('Next song. The queue is empty'), findsOneWidget);
      expect(find.text('Queue is empty — add a song'), findsOneWidget);
      expect(find.text("You're hosting · 0 in the room"), findsOneWidget);
      // A listener’s button isn’t here.
      expect(find.text('✋ Request to Sing'), findsNothing);
    });

    screenTest('the participants are counted in the LIVE badge and listed on a tap', (
      tester,
    ) async {
      final s = _Screen(tester, _host);
      await s.open();
      s.fakes.socket.fire('studio_presence_update', {
        'allUsers': [
          {'userId': 'me', 'name': 'Mina'},
          {'userId': 'u2', 'name': 'Ari'},
        ],
      });
      await s.settle();
      expect(find.text('LIVE 2'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Live. 2 people in room'));
      await s.settle();
      expect(find.text('In This Room (2)'), findsOneWidget);
      expect(find.text('Ari'), findsOneWidget);
    });

    screenTest('a dropped connection says Reconnecting, and the badge goes quiet', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();
      s.fakes.socket.serverDisconnect();
      await s.settle();

      expect(find.text('Reconnecting…'), findsOneWidget);
      expect(find.bySemanticsLabel('Reconnecting. 0 people in room'), findsOneWidget);

      s.fakes.socket.serverConnect();
      await s.settle();
      expect(find.text('Reconnecting…'), findsNothing);
    });

    screenTest('a guest waiting for the room’s song sees a loading view they can leave', (
      tester,
    ) async {
      final s = _Screen(tester, _guest);
      await s.open(joined: null);

      expect(find.text('Loading song…'), findsOneWidget);
      expect(find.bySemanticsLabel('Go back'), findsOneWidget);
    });

    screenTest('a song that will not load shows why, and Retry loads it', (tester) async {
      final fakes = KaraokeFakes();
      fakes.music.onSong = (_) async => throw const KaraokeLoadException('Song not found');
      final s = _Screen(tester, _host, fakes: fakes);
      await s.open();

      expect(find.text("Couldn't load this song"), findsOneWidget);
      expect(find.text('Song not found'), findsOneWidget);

      fakes.music.onSong = (id) async => song(id);
      await tester.tap(find.text('Retry'));
      await s.settle();
      expect(find.text("Couldn't load this song"), findsNothing);
      expect(find.text('Song m1'), findsOneWidget);
    });

    screenTest('a song with no lyric lines at all offers the next in the queue', (tester) async {
      final fakes = KaraokeFakes();
      fakes.music.onSong = (id) async => song(id, lyrics: const []);
      final s = _Screen(tester, _host, fakes: fakes);
      await s.open(
        joined: {
          'queue': [
            {'musicId': 'm2', 'title': 'Two', 'artist': 'A', 'queuedByName': 'Hana'},
          ],
        },
      );

      expect(find.text('No lyrics for this song'), findsOneWidget);
      await tester.tap(find.text('Next in queue'));
      await s.settle();
      expect(s.emitted('play_next_song'), hasLength(1));
    });
  });

  group('a listener', () {
    screenTest('gets Request to Sing and the queue, not a record button', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'LISTENER');

      expect(find.text('✋ Request to Sing'), findsOneWidget);
      expect(find.bySemanticsLabel('Queue, 0 songs'), findsOneWidget);
      expect(find.bySemanticsLabel('Start recording'), findsNothing);
      expect(find.text("Watching · you're a listener"), findsOneWidget);
      expect(find.bySemanticsLabel('Song position'), findsOneWidget);
    });

    screenTest('can ask, see it is sent, and take it back', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'LISTENER');

      await tester.tap(find.text('✋ Request to Sing'));
      await s.settle();
      expect(s.emitted('request_singer'), hasLength(1));
      expect(find.text('Request sent'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await s.settle();
      expect(s.emitted('cancel_singer_request'), hasLength(1));
      expect(find.text('✋ Request to Sing'), findsOneWidget);
    });

    screenTest('becomes a singer when approved, and gets the singer’s controls', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'LISTENER');
      await tester.tap(find.text('✋ Request to Sing'));
      await s.settle();

      s.fakes.socket.fire('singer_approved', {'userId': 'me'});
      await s.settle();

      expect(
        find.textContaining("You're now a singer! You can add songs to the queue."),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Start recording'), findsOneWidget);
      expect(find.text('Queue'), findsOneWidget);
      expect(find.text('My Songs'), findsOneWidget);
      expect(find.text('✋ Request to Sing'), findsNothing);
    });

    screenTest('is told who is singing', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'LISTENER');
      s.fakes.socket.fire('recording_started', {
        'performers': [
          {'userId': 'u2', 'name': 'Ari'},
        ],
      });
      await s.settle();
      expect(find.text("Ari is singing · you're listening"), findsOneWidget);
    });

    screenTest('sees the countdown in the status line, not over the screen', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'LISTENER');
      s.fakes.socket.fire('countdown_started', {'seconds': 3});
      await s.settle(const Duration(milliseconds: 200));

      expect(find.text('Take starts in 3…'), findsOneWidget);
      expect(find.text('GO!'), findsNothing);
      await s.settle(const Duration(seconds: 1));
      expect(find.text('Take starts in 2…'), findsOneWidget);
    });

    screenTest('leaving is immediate, and tells the room', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'LISTENER');

      await s.tapLabel('Leave recording session');
      await s.settle();

      expect(find.text('root'), findsOneWidget);
      expect(s.emitted('leave_studio'), [
        {'studioId': 'room-1'},
      ]);
    });
  });

  group('a take', () {
    screenTest('counts down over the screen, then records in stage mode', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();

      await s.tapLabel('Start recording');
      expect(find.text('3'), findsOneWidget);
      expect(s.emitted('recording_countdown'), hasLength(1));
      expect(find.bySemanticsLabel('Cancel countdown'), findsOneWidget);

      await s.settle(const Duration(seconds: 1));
      expect(find.text('2'), findsOneWidget);
      await s.settle(const Duration(seconds: 1));
      expect(find.text('1'), findsOneWidget);
      await s.settle(const Duration(seconds: 1));
      expect(find.text('GO!'), findsOneWidget);
      expect(find.semantics.byLabel('Cancel countdown'), findsNothing);

      await s.settle(const Duration(milliseconds: 1000));
      expect(find.text('GO!'), findsNothing);
      expect(s.state.isRecording, isTrue);
      expect(find.text('REC  00:00'), findsOneWidget);
      // Stage mode: the chrome is hidden, and Show is the way back.
      expect(find.semantics.byLabel('Show controls'), findsOneWidget);
      expect(find.semantics.byLabel('Room options'), findsNothing);
      expect(find.semantics.byLabel(RegExp('^Retake')), findsNothing);
      expect(find.bySemanticsLabel('Stop recording'), findsOneWidget);
    });

    screenTest('Show brings the controls back for four seconds', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();
      await s.startTake();

      await s.tapLabel('Show controls');
      await s.settle(const Duration(milliseconds: 300));
      expect(find.bySemanticsLabel('Room options'), findsOneWidget);
      // Back to dimmed and disabled mid-take: reassurance, not navigation.
      expect(find.bySemanticsLabel(RegExp('^Retake')), findsOneWidget);

      await s.settle(const Duration(seconds: 3));
      expect(find.bySemanticsLabel('Room options'), findsOneWidget);
      await s.settle(const Duration(seconds: 2));
      expect(find.semantics.byLabel('Room options'), findsNothing);
      expect(find.bySemanticsLabel('Show controls'), findsOneWidget);
    });

    screenTest('a touch while the controls are showing keeps them up', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();
      await s.startTake();
      await s.tapLabel('Show controls');
      await s.settle(const Duration(seconds: 3));

      // Anywhere on the screen counts.
      await tester.tapAt(const Offset(200, 400));
      await s.settle(const Duration(seconds: 3));
      expect(find.bySemanticsLabel('Room options'), findsOneWidget);
      await s.settle(const Duration(seconds: 2));
      expect(find.semantics.byLabel('Room options'), findsNothing);
    });

    screenTest('a screen reader keeps the controls up', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();
      await s.startTake();
      // ensureSemantics alone isn't "accessible navigation"; turn it on.
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        accessibleNavigation: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await s.settle(const Duration(milliseconds: 200));

      await s.tapLabel('Show controls');
      await s.settle(const Duration(seconds: 10));
      expect(find.bySemanticsLabel('Room options'), findsOneWidget);
    });

    screenTest('Cancel stops the countdown for the room', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();
      await s.tapLabel('Start recording');
      await s.settle(const Duration(milliseconds: 300));

      await tester.tap(find.bySemanticsLabel('Cancel countdown'));
      await s.settle();
      expect(s.emitted('cancel_countdown'), hasLength(1));
      expect(find.text('3'), findsNothing);
      expect(s.state.isCountingDown, isFalse);
    });

    screenTest('after a take, Retake, Preview and Save are in the row', (tester) async {
      final s = _Screen(tester, _host);
      s.fakes.recorder.file = '/tmp/take-1.m4a';
      await s.open();
      await s.startTake();
      await s.settle(const Duration(seconds: 2));

      await s.tapLabel('Stop recording');
      await s.settle(const Duration(seconds: 2));

      expect(find.text('Take ready'), findsOneWidget);
      expect(find.bySemanticsLabel('Preview takes'), findsOneWidget);
      expect(find.bySemanticsLabel('Save recording'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Retake')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Next song')), findsNothing);
      // The ⋯ menu can drop just the newest.
      await s.tapLabel('Room options');
      await s.settle();
      final menu = find.byType(Dialog);
      expect(find.descendant(of: menu, matching: find.text('Preview')), findsOneWidget);
      expect(find.descendant(of: menu, matching: find.text('Delete last take')), findsOneWidget);
    });

    screenTest('Save merges and asks to leave when the server is done', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();
      await s.startTake();
      await s.tapLabel('Stop recording');
      await s.settle(const Duration(seconds: 2));

      await s.tapLabel('Save recording');
      await s.settle();
      expect(s.fakes.studio.calls, contains(startsWith('save-recording room-1 m1')));
      expect(find.text('Merging takes…'), findsOneWidget);
      expect(find.bySemanticsLabel('Saving recording'), findsOneWidget);

      s.fakes.socket.fire('recording_saved', {'studioId': 'room-1'});
      await s.settle();
      expect(find.text('Recording saved successfully!'), findsOneWidget);

      await tester.tap(find.text('Go Back'));
      await s.settle();
      expect(find.text('root'), findsOneWidget);
    });

    screenTest('Retake asks before discarding everyone’s takes', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();
      await s.startTake();
      await s.tapLabel('Stop recording');
      await s.settle(const Duration(seconds: 2));

      await tester.tap(find.bySemanticsLabel(RegExp('^Retake')));
      await s.settle();
      expect(find.text('Discard takes?'), findsOneWidget);
      expect(find.text("Discard all 1 take? This can't be undone."), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await s.settle();
      expect(s.emitted('discard_takes'), isEmpty);

      await tester.tap(find.bySemanticsLabel(RegExp('^Retake')));
      await s.settle();
      await tester.tap(find.text('Discard'));
      await s.settle();
      expect(s.emitted('discard_takes'), hasLength(1));
      expect(find.bySemanticsLabel('Start recording'), findsOneWidget);
      expect(find.text('Take ready'), findsNothing);
    });

    screenTest('a failed upload says so in the status line, and Retry resends', (tester) async {
      final s = _Screen(tester, _host);
      s.fakes.socket.ackReplies['audio_chunk'] = (_) => {'error': 'nope'};
      await s.open();
      await s.startTake();
      await s.tapLabel('Stop recording');
      await s.settle(const Duration(seconds: 2));

      expect(find.text("Your take didn't upload"), findsOneWidget);
      // Save is held until the take is safe.
      expect(
        tester
            .widget<Opacity>(
              find
                  .ancestor(
                    of: find.bySemanticsLabel('Save recording'),
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity,
        lessThan(1),
      );

      s.fakes.socket.ackReplies['audio_chunk'] = (_) => <String, Object?>{};
      await tester.tap(find.bySemanticsLabel('Retry'));
      await s.settle();
      expect(find.text("Your take didn't upload"), findsNothing);
      expect(s.state.takes.single.uploaded, isTrue);
    });
  });

  group('leaving as the host', () {
    screenTest('asks first, then closes the room for everyone', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();

      await s.tapLabel('Leave recording session');
      await s.settle();
      expect(find.text('Close Studio'), findsOneWidget);
      expect(
        find.text('Are you sure? Everyone will be disconnected, and the room will be deleted.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Close'));
      await s.settle();

      expect(s.emitted('close_studio'), hasLength(1));
      expect(s.fakes.studio.calls, contains('close room-1'));
      expect(find.text('collab hub'), findsOneWidget);
    });

    screenTest('Cancel stays', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();
      await s.tapLabel('Leave recording session');
      await s.settle();

      await tester.tap(find.text('Cancel'));
      await s.settle();
      expect(find.text('Close Studio'), findsNothing);
      expect(s.emitted('close_studio'), isEmpty);
      expect(find.text('Song m1'), findsOneWidget);
    });

    screenTest('the system back button asks the same', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();

      await tester.binding.handlePopRoute();
      await s.settle();
      expect(find.text('Close Studio'), findsOneWidget);
    });

    screenTest('a take in progress and unsaved takes are named', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();
      await s.startTake();
      await s.tapLabel('Stop recording');
      await s.settle(const Duration(seconds: 2));
      await s.startTake();
      await s.tapLabel('Show controls');
      await s.settle(const Duration(milliseconds: 300));

      await s.tapLabel('Leave recording session');
      await s.settle();
      expect(
        find.textContaining('The take in progress will be lost. 1 unsaved take will be lost.'),
        findsOneWidget,
      );
    });

    screenTest('a singer mid-take is asked before leaving', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'SINGER');
      s.fakes.socket.fire('recording_started', {});
      await s.settle(const Duration(seconds: 2));
      expect(s.state.isRecording, isTrue);

      await s.tapLabel('Show controls');
      await s.settle(const Duration(milliseconds: 300));
      await s.tapLabel('Leave recording session');
      await s.settle();
      expect(find.text('Leave the take?'), findsOneWidget);

      await tester.tap(find.text('Leave'));
      await s.settle(const Duration(seconds: 2));
      expect(find.text('root'), findsOneWidget);
      expect(s.emitted('leave_studio'), hasLength(1));
    });
  });

  group('the room', () {
    screenTest('closing under us leaves with a note', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'LISTENER');

      s.fakes.socket.fire('studio_closed', {'studioId': 'room-1', 'message': 'Owner left'});
      await s.settle();

      expect(find.text('collab hub'), findsOneWidget);
      expect(find.textContaining('Studio Closed'), findsOneWidget);
      expect(find.textContaining('Owner left'), findsOneWidget);
    });

    screenTest('a wrong key explains and goes back', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(joined: null);

      s.fakes.socket.fire('join_studio_failed', {'message': 'Invalid studio key'});
      await s.settle();
      expect(find.text('Invalid Room Key'), findsOneWidget);

      await tester.tap(find.text('Go Back'));
      await s.settle();
      expect(find.text('root'), findsOneWidget);
    });

    screenTest('a room with nothing live says so and offers to leave', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(
        joined: {
          'musicId': null,
          'users': [
            {'userId': 'me', 'name': 'Mina', 'role': 'LISTENER', 'isConnected': true},
          ],
        },
      );

      expect(find.text('Room Not Active'), findsOneWidget);
      await tester.tap(find.text('Go Back'));
      await s.settle();
      expect(find.text('root'), findsOneWidget);
    });

    screenTest('a late approval of a cancelled request is confirmed first', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'LISTENER');
      await tester.tap(find.text('✋ Request to Sing'));
      await s.settle();
      await tester.tap(find.text('Cancel'));
      await s.settle();

      s.fakes.socket.fire('singer_approved', {'userId': 'me'});
      await s.settle();
      expect(find.text('You were approved'), findsOneWidget);
      expect(s.state.role, StudioRole.listener);

      await tester.tap(find.text('Join'));
      await s.settle();
      expect(s.state.role, StudioRole.singer);
    });
  });

  group('the host’s extras', () {
    screenTest('singer requests show in the status line and are answered from a panel', (
      tester,
    ) async {
      final s = _Screen(tester, _host);
      await s.open();

      s.fakes.socket.fire('singer_request', {
        'userId': 'u1',
        'user': {'name': 'Ari'},
      });
      await s.settle();
      expect(find.text('Ari wants to sing'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('View'));
      await s.settle();
      expect(find.bySemanticsLabel('Approve Ari'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Approve Ari'));
      await s.settle();
      expect(s.emitted('approve_singer'), [
        {'studioId': 'room-1', 'userId': 'u1'},
      ]);
      expect(find.text('Ari wants to sing'), findsNothing);
    });

    screenTest('several requests are counted, and Deny answers one', (tester) async {
      final s = _Screen(tester, _host);
      await s.open();
      for (final id in ['u1', 'u2']) {
        s.fakes.socket.fire('singer_request', {
          'userId': id,
          'user': {'name': 'User $id'},
        });
      }
      await s.settle();
      expect(find.text('2 people want to sing'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('View'));
      await s.settle();
      await tester.tap(find.bySemanticsLabel('Deny User u2'));
      await s.settle();
      expect(s.emitted('reject_singer'), [
        {'studioId': 'room-1', 'userId': 'u2'},
      ]);
      expect(find.text('User u1 wants to sing'), findsOneWidget);
    });

    screenTest('Next song asks, and moves the room on without leaving', (tester) async {
      final s = _Screen(tester, _host);
      await s.open(
        joined: {
          'queue': [
            {'musicId': 'm2', 'title': 'Two', 'artist': 'A', 'queuedByName': 'Hana'},
          ],
        },
      );
      expect(find.text('Two'), findsOneWidget, reason: 'in the Up next chip');

      await s.tapLabel('Next song: Two');
      await s.settle();
      expect(find.text('Next song'), findsWidgets);
      expect(find.text('Switch to "Two"?'), findsOneWidget);

      await tester.tap(find.text('Switch'));
      await s.settle();
      expect(s.emitted('play_next_song'), hasLength(1));
      expect(find.text('Song m1'), findsOneWidget);
    });

    screenTest('the room can be shared from the menu, and its code copied', (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final s = _Screen(tester, _host);
      await s.open();

      await s.tapLabel('Room options');
      await s.settle();
      expect(find.text('Share Room'), findsOneWidget);
      expect(find.text('ABC123'), findsOneWidget);

      await tester.tap(find.text('ABC123'));
      await s.settle(const Duration(milliseconds: 200));
      expect(copied, ['ABC123']);
      expect(find.text('Code Copied!'), findsWidgets);
      await s.settle(const Duration(seconds: 3));
    });

    screenTest('a public room’s menu has no code', (tester) async {
      final s = _Screen(tester, const KaraokeArgs(studioId: 'room-1', songId: 'm1'));
      await s.open();
      await s.tapLabel('Room options');
      await s.settle();
      expect(find.text('Share Room'), findsOneWidget);
      expect(find.text('Room Code'), findsNothing);
    });
  });

  group('the queue', () {
    screenTest('lists what is next, and the host can remove or play it', (tester) async {
      final s = _Screen(tester, _host);
      await s.open(
        joined: {
          'queue': [
            {'musicId': 'm2', 'title': 'Two', 'artist': 'Duo', 'queuedByName': 'Hana'},
            {'musicId': 'm3', 'title': 'Three', 'artist': 'Trio', 'queuedByName': 'Ari'},
          ],
        },
      );

      await s.tapLabel('Up next: Two. Queue, 2 songs');
      await s.settle();
      expect(find.text('Song Queue (2)'), findsOneWidget);
      expect(find.text('NOW PLAYING'), findsOneWidget);
      expect(find.text('Added by Hana'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove Three from queue'));
      await s.settle();
      expect(s.emitted('remove_queued_song'), [
        {'studioId': 'room-1', 'index': 1},
      ]);

      await tester.tap(find.bySemanticsLabel('Play next song in queue'));
      await s.settle();
      expect(s.emitted('play_next_song'), hasLength(1));
      expect(find.text('Song Queue (2)'), findsNothing, reason: 'the sheet closes');
    });

    screenTest('a listener can open it, but only to ask to sing', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'LISTENER');

      await s.tapLabel('Queue, 0 songs');
      await s.settle();
      expect(find.text('Song Queue (0)'), findsOneWidget);
      expect(find.text('+ Add'), findsNothing);
      expect(find.byTooltip('Remove Two from queue'), findsNothing);
      expect(find.bySemanticsLabel('Request to sing'), findsWidgets);
    });

    screenTest('a singer searches the songs and adds one', (tester) async {
      final s = _Screen(tester, _guest);
      s.fakes.music.onMusics = () async => [
        track('s1', title: 'Butter', artist: 'BTS'),
        track('s2', title: 'Dynamite', artist: 'BTS'),
      ];
      await s.open(role: 'SINGER');

      await s.tapLabel('Queue');
      await s.settle();
      await tester.tap(find.bySemanticsLabel('Add a song to the queue').first);
      await s.settle();
      expect(find.text('Add Song'), findsOneWidget);
      expect(find.text('Butter'), findsOneWidget);
      expect(s.fakes.music.calls, contains('musics'));

      await tester.tap(find.bySemanticsLabel('Add to queue: Dynamite by BTS'));
      await s.settle();
      expect(s.emitted('queue_song'), [
        {'studioId': 'room-1', 'musicId': 's2'},
      ]);
      expect(find.text('Add Song'), findsNothing, reason: 'back on the queue');
    });

    screenTest('a song already in the queue cannot be added again', (tester) async {
      final s = _Screen(tester, _guest);
      s.fakes.music.onMusics = () async => [track('m2', title: 'Two', artist: 'Duo')];
      await s.open(
        role: 'SINGER',
        joined: {
          'queue': [
            {'musicId': 'm2', 'title': 'Two', 'artist': 'Duo', 'queuedByName': 'Hana'},
          ],
        },
      );

      await s.tapLabel('Up next: Two. Queue, 1 song');
      await s.settle();
      await tester.tap(find.bySemanticsLabel('Add a song to the queue').first);
      await s.settle();

      expect(find.bySemanticsLabel('Already queued: Two by Duo'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Already queued: Two by Duo'));
      await s.settle();
      expect(s.emitted('queue_song'), isEmpty);
    });
  });

  group('first-run tours', () {
    screenTest('a listener is shown theirs once, and Skip remembers it', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'LISTENER', prefs: const {});

      await s.settle(const Duration(seconds: 1));
      expect(find.text("You're listening in"), findsOneWidget);
      expect(find.text('1 / 8'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await s.settle();
      expect(find.text('What’s happening now'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await s.settle();
      expect(find.text("You're listening in"), findsOneWidget);

      await tester.tap(find.text('Skip'));
      await s.settle();
      expect(find.text("You're listening in"), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(KaraokeTour.listener.prefsKey), isTrue);
    });

    screenTest('a tour already seen is not shown again', (tester) async {
      final s = _Screen(tester, _guest);
      await s.open(role: 'LISTENER');
      await s.settle(const Duration(seconds: 2));
      expect(find.text("You're listening in"), findsNothing);
    });

    screenTest('the host’s tour walks to the end, and the help button replays it', (tester) async {
      final s = _Screen(tester, _host);
      await s.open(prefs: const {});
      await s.settle(const Duration(seconds: 1));

      expect(find.text('Sing with the track'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('Next'));
        await s.settle(const Duration(milliseconds: 300));
      }
      expect(find.text('Got it'), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await s.settle();
      expect(find.text('Sing with the track'), findsNothing);

      await s.tapLabel('Replay tutorial');
      await s.settle();
      expect(find.text('Sing with the track'), findsOneWidget);
    });

    screenTest('a tour waits while a take is under way', (tester) async {
      final s = _Screen(tester, _host);
      await s.open(prefs: const {}, joined: null);
      // The song is up and the tour is waiting out its settling time. A
      // countdown starts first, and the tour never interrupts one.
      await s.controller.toggleRecord();
      await s.settle(const Duration(seconds: 2));
      expect(s.state.isCountingDown, isTrue);
      expect(find.text('Sing with the track'), findsNothing);
    });
  });

  group('SessionStatusStrip', () {
    Future<void> pumpStrip(
      WidgetTester tester, {
      StudioRole role = StudioRole.producer,
      bool connected = true,
      bool hasConnected = true,
      UploadPhase phase = UploadPhase.idle,
      String message = '',
      bool isSaving = false,
      bool counting = false,
      bool recording = false,
      List<String> performers = const [],
      String? host,
      int takes = 0,
      int requests = 0,
      bool previewPlaying = false,
      bool preparing = false,
    }) => tester.pumpWidget(
      MaterialApp(
        theme: buildChummeTheme(),
        home: Scaffold(
          body: SessionStatusStrip(
            role: role,
            connected: connected,
            hasConnected: hasConnected,
            uploadPhase: phase,
            uploadMessage: message,
            isSaving: isSaving,
            isCountingDown: counting,
            countdownSeconds: 2,
            isRecording: recording,
            recordingTimeLabel: '00:07',
            performerNames: performers,
            participantCount: 4,
            hostName: host,
            takeCount: takes,
            requests: [
              for (var i = 0; i < requests; i++) SingerRequest(userId: 'u$i', userName: 'User $i'),
            ],
            requestsOpen: false,
            onToggleRequests: () {},
            isPreviewPlaying: previewPlaying,
            isPreparingPreview: preparing,
            onStopPreview: () {},
            onRetryUpload: () {},
          ),
        ),
      ),
    );

    testWidgets('shows the one most important thing, in the agreed order', (tester) async {
      Future<void> expectText(String text, Future<void> Function() pump) async {
        await pump();
        expect(find.text(text), findsOneWidget, reason: text);
      }

      // Everything at once: a dropped connection outranks all of it.
      await expectText(
        'Reconnecting…',
        () => pumpStrip(
          tester,
          connected: false,
          phase: UploadPhase.error,
          counting: true,
          recording: true,
          requests: 1,
        ),
      );
      await expectText(
        'Connecting to the room…',
        () => pumpStrip(tester, connected: false, hasConnected: false),
      );
      await expectText(
        "Your take didn't upload",
        () => pumpStrip(tester, phase: UploadPhase.error, counting: true, recording: true),
      );
      await expectText('Starting in 2…', () => pumpStrip(tester, counting: true, recording: true));
      await expectText(
        'Take starts in 2…',
        () => pumpStrip(tester, role: StudioRole.listener, counting: true),
      );
      await expectText(
        'REC  00:07',
        () => pumpStrip(tester, recording: true, phase: UploadPhase.uploading, requests: 2),
      );
      await expectText(
        'Uploading your voice...',
        () => pumpStrip(tester, phase: UploadPhase.uploading, message: 'Uploading your voice...'),
      );
      await expectText(
        'Uploading your take…',
        () => pumpStrip(tester, phase: UploadPhase.uploading),
      );
      await expectText('Merging takes…', () => pumpStrip(tester, isSaving: true, requests: 1));
      await expectText('User 0 wants to sing', () => pumpStrip(tester, requests: 1, takes: 1));
      await expectText('3 people want to sing', () => pumpStrip(tester, requests: 3));
      await expectText('Preparing preview…', () => pumpStrip(tester, preparing: true, takes: 1));
      await expectText('Playing preview', () => pumpStrip(tester, previewPlaying: true, takes: 1));
      await expectText('Take ready', () => pumpStrip(tester, takes: 1));
      await expectText('2 takes ready', () => pumpStrip(tester, takes: 2));
      await expectText("You're hosting · 4 in the room", () => pumpStrip(tester));
    });

    testWidgets('says what a singer or listener should know', (tester) async {
      Future<void> expectText(String text, Future<void> Function() pump) async {
        await pump();
        expect(find.text(text), findsOneWidget, reason: text);
      }

      await expectText(
        "You're a singer · the host starts each take",
        () => pumpStrip(tester, role: StudioRole.singer),
      );
      await expectText(
        "You're a singer · Hana is hosting",
        () => pumpStrip(tester, role: StudioRole.singer, host: 'Hana'),
      );
      await expectText(
        'Your take was sent to Hana',
        () => pumpStrip(tester, role: StudioRole.singer, host: 'Hana', phase: UploadPhase.complete),
      );
      await expectText(
        'Your take was sent to the host',
        () => pumpStrip(tester, role: StudioRole.singer, phase: UploadPhase.complete),
      );
      await expectText(
        "Watching · you're a listener",
        () => pumpStrip(tester, role: StudioRole.listener),
      );
      await expectText(
        "Ari is singing · you're listening",
        () => pumpStrip(tester, role: StudioRole.listener, performers: ['Ari']),
      );
      await expectText(
        "2 people are singing · you're listening",
        () => pumpStrip(tester, role: StudioRole.listener, performers: ['Ari', 'Bo']),
      );
      // A listener never sees a singer's upload or the host's requests.
      await expectText(
        "Watching · you're a listener",
        () => pumpStrip(tester, role: StudioRole.listener, phase: UploadPhase.error, requests: 2),
      );
    });
  });

  group('the lyrics', () {
    final lines = [for (var i = 0; i < 30; i++) LyricLine(time: i * 10.0, text: 'Line $i')];

    testWidgets('the current line is large and bright, and the rest fall away', (tester) async {
      tester.view
        ..physicalSize = const Size(400, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildChummeTheme(),
          home: Scaffold(body: LyricsDisplay(lyrics: lines, currentIndex: 3)),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      TextStyle style(String text) => tester.widget<Text>(find.text(text)).style!;
      expect(style('Line 3').fontSize, ChummeType.displayMd);
      expect(style('Line 3').fontWeight, FontWeight.w700);
      expect(style('Line 2').fontSize, ChummeType.subtitle);
      expect(style('Line 4').fontSize, ChummeType.subtitle);

      double opacity(String text) => tester
          .widget<AnimatedOpacity>(
            find.ancestor(of: find.text(text), matching: find.byType(AnimatedOpacity)).first,
          )
          .opacity;
      expect(opacity('Line 3'), 1);
      expect(opacity('Line 4'), 0.5);
      expect(opacity('Line 2'), 0.3);
      expect(opacity('Line 5'), 0.3);
      expect(opacity('Line 1'), 0.18);
      expect(opacity('Line 0'), 0.1);
      expect(opacity('Line 9'), 0.18);
    });

    testWidgets('scrolls to keep the current line in view as the song plays', (tester) async {
      tester.view
        ..physicalSize = const Size(400, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final position = ValueNotifier<int>(0);
      addTearDown(position.dispose);
      final changes = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildChummeTheme(),
          home: Scaffold(
            body: SyncedLyrics(lyrics: lines, position: position, onLineChange: changes.add),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(scrollable.position.pixels, 0);

      position.value = 200000; // 200s, with the 500ms head start: line 20
      await tester.pump(); // the line changes, and the scroll is armed
      await tester.pump(); // the scroll starts
      await tester.pump(const Duration(milliseconds: 400));

      expect(changes.last, 20);
      expect(scrollable.position.pixels, greaterThan(300));
      final box = tester.getRect(find.text('Line 20'));
      expect(box.top, greaterThan(0));
      expect(box.top, lessThan(900));
    });

    testWidgets('the line changes 500ms before the vocal, and only when it changes', (
      tester,
    ) async {
      final position = ValueNotifier<int>(0);
      addTearDown(position.dispose);
      final changes = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildChummeTheme(),
          home: Scaffold(
            body: SyncedLyrics(lyrics: lines, position: position, onLineChange: changes.add),
          ),
        ),
      );

      position.value = 9400;
      await tester.pump();
      expect(changes.last, 0);
      position.value = 9500;
      await tester.pump();
      expect(changes.last, 1);
      final count = changes.length;
      position.value = 12000;
      await tester.pump();
      expect(changes, hasLength(count), reason: 'same line');
    });

    testWidgets('with no lyrics yet, says it is waiting', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildChummeTheme(),
          home: const Scaffold(body: LyricsDisplay(lyrics: [], currentIndex: -1)),
        ),
      );
      expect(find.text('♪ Waiting for lyrics...'), findsOneWidget);
    });
  });

  group('the progress bar', () {
    Future<List<int>> pumpBar(
      WidgetTester tester, {
      required bool interactive,
      bool thin = false,
      int position = 30000,
    }) async {
      tester.view
        ..physicalSize = const Size(400, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final notifier = ValueNotifier<int>(position);
      addTearDown(notifier.dispose);
      final seeks = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildChummeTheme(),
          home: Scaffold(
            body: Center(
              child: SyncedProgressBar(
                position: notifier,
                duration: const Duration(seconds: 120),
                onSeek: seeks.add,
                interactive: interactive,
                thin: thin,
              ),
            ),
          ),
        ),
      );
      return seeks;
    }

    testWidgets('shows the time so far and the time left', (tester) async {
      await pumpBar(tester, interactive: false);
      expect(find.text('00:30'), findsOneWidget);
      expect(find.text('-01:30'), findsOneWidget);
    });

    testWidgets('the host can tap anywhere on it to move the song', (tester) async {
      final seeks = await pumpBar(tester, interactive: true);
      final rect = tester.getRect(find.byType(SyncedProgressBar));
      // The track spans the bar less 24 each side: tap halfway along it.
      await tester.tapAt(Offset(rect.center.dx, rect.center.dy - 8));
      await tester.pump();
      expect(seeks.single, closeTo(60000, 1500));
    });

    testWidgets('dragging it scrubs, and lets go with one seek', (tester) async {
      final seeks = await pumpBar(tester, interactive: true);
      final rect = tester.getRect(find.byType(SyncedProgressBar));
      final start = Offset(rect.left + 24 + 10, rect.center.dy - 8);
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(const Offset(150, 0));
      await tester.pump();
      // While dragging, the label follows the thumb.
      expect(find.text('00:30'), findsNothing);
      await gesture.up();
      await tester.pump();

      expect(seeks, hasLength(1));
      expect(seeks.single, greaterThan(30000));
    });

    testWidgets('anyone else gets a read-only bar', (tester) async {
      final seeks = await pumpBar(tester, interactive: false);
      final rect = tester.getRect(find.byType(SyncedProgressBar));
      await tester.tapAt(Offset(rect.center.dx, rect.center.dy - 8));
      await tester.pump();
      expect(seeks, isEmpty);
    });

    testWidgets('can be moved by a screen reader in five-second steps', (tester) async {
      final semantics = tester.ensureSemantics();
      final seeks = await pumpBar(tester, interactive: true);
      tester.semantics.increase(find.semantics.byLabel('Song position'));
      tester.semantics.decrease(find.semantics.byLabel('Song position'));
      expect(seeks, [35000, 25000]);
      semantics.dispose();
    });

    testWidgets('thin is a bare line with no times', (tester) async {
      await pumpBar(tester, interactive: false, thin: true);
      expect(find.text('00:30'), findsNothing);
      expect(tester.getSize(find.byType(SyncedProgressBar)).height, 44);
    });
  });
}
