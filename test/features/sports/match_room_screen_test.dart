import 'dart:async';

import 'package:chumme/core/files/file_upload_repository.dart';
import 'package:chumme/core/network/connectivity.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/providers/voice_playback.dart';
import 'package:chumme/features/community/providers/voice_recording.dart';
import 'package:chumme/features/sports/data/sport_models.dart';
import 'package:chumme/features/sports/data/sports_repository.dart';
import 'package:chumme/features/sports/screens/match_room_screen.dart';
import 'package:chumme/features/sports/widgets/match_composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../community/fake_room_socket.dart';
import '../community/fake_voice_player.dart';
import '../community/fake_voice_recorder.dart';
import 'fake_sports_repository.dart';

void main() {
  late FakeSportsRepository repo;
  late FakeRoomSocket socket;
  late FakeFileUploadRepository uploads;

  Future<void> pumpRoom(
    WidgetTester tester, {
    String? side,
    SportFixture? seed,
    AppUser? user,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sportsRepositoryProvider.overrideWithValue(repo),
          currentUserProvider.overrideWithValue(user),
          ensureRoomSocketProvider.overrideWithValue(() async => socket),
          isOnlineProvider.overrideWithValue(const AsyncData(true)),
          voicePlayerFactoryProvider.overrideWithValue(FakeVoicePlayer.new),
          voiceRecorderFactoryProvider.overrideWithValue(FakeVoiceRecorder.new),
          fileUploadRepositoryProvider.overrideWithValue(uploads),
        ],
        child: MaterialApp(
          theme: buildChummeTheme(),
          home: MatchRoomScreen(eventId: 'ev1', preferredTeamId: side, seed: seed ?? fixture()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    socket = FakeRoomSocket(connected: true);
    uploads = FakeFileUploadRepository();
    repo = FakeSportsRepository()
      ..fixtureList = [fixture(home: 1)]
      ..latest = (
        items: [
          sportMsg('goal', system: 'GOAL — 1-0 34\'', minute: 3),
          sportMsg('kick', system: 'Kick off — Napoli vs Bologna', minute: 1),
        ],
        hasMore: false,
        nextCursor: null,
      );
  });

  testWidgets('the board, the bot’s commentary, and the side picker', (tester) async {
    await pumpRoom(tester);

    expect(find.text('42 here'), findsOneWidget);
    expect(find.text('Napoli'), findsWidgets);
    expect(find.text('Bologna'), findsWidgets);
    expect(find.bySemanticsLabel('Napoli 1, Bologna 0'), findsOneWidget);
    expect(find.text('GOAL — 1-0 34\''), findsOneWidget);
    expect(find.text('Kick off — Napoli vs Bologna'), findsOneWidget);
    expect(find.text('Who are you cheering for?'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Support Bologna'));
    await tester.pumpAndSettle();

    expect(find.text('Who are you cheering for?'), findsNothing);
    expect(find.text('Tap to record'), findsOneWidget);
    expect(find.bySemanticsLabel('You are supporting Bologna. Change side.'), findsOneWidget);
  });

  testWidgets('a tapped crest enters on that side, and the board turns round', (tester) async {
    await pumpRoom(tester, side: 'napoli');

    expect(find.text('Who are you cheering for?'), findsNothing);
    // Supporting the home side puts Napoli on the right, so the score reads
    // away-first on screen.
    expect(find.bySemanticsLabel('Bologna 0, Napoli 1'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('You are supporting Napoli. Change side.'));
    await tester.pumpAndSettle();
    expect(find.text('Who are you cheering for?'), findsOneWidget);
  });

  testWidgets('before kickoff the board shows a dash, not 0–0', (tester) async {
    final upcoming = fixture(status: SportEventStatus.scheduled, clock: null);
    repo
      ..fixtureList = [upcoming]
      ..latest = (items: const [], hasMore: false, nextCursor: null);
    await pumpRoom(tester, seed: upcoming);

    expect(find.bySemanticsLabel('No score yet'), findsOneWidget);
    expect(find.text('20:00'), findsOneWidget);
    expect(find.text('No messages yet — say something.'), findsOneWidget);
  });

  testWidgets('a signed-in member can open the AI voice generator', (tester) async {
    await pumpRoom(
      tester,
      side: 'napoli',
      user: AppUser.fromJson({'id': 'member', 'role': 'USER'}),
    );
    expect(find.byTooltip('Create AI voice comment'), findsOneWidget);
  });

  group('recording a voice note', () {
    const prompt = 'What’s the biggest moment so far?';
    Finder mic() => find.bySemanticsLabel('Record a voice message');
    Finder stop() => find.bySemanticsLabel('Stop and send voice message');

    /// On screen. `find.text` alone also finds the wordings the dock lays out
    /// unseen to hold its height.
    Finder shown(String text) => find.text(text).hitTestable();

    double dockHeight(WidgetTester tester) => tester.getSize(find.byType(MatchComposer)).height;

    /// Everything in the room that has to outlast a take.
    void expectRoomIntact() {
      expect(shown(prompt), findsOneWidget);
      expect(find.bySemanticsLabel('Bologna 0, Napoli 1'), findsOneWidget);
      expect(shown('GOAL — 1-0 34\''), findsOneWidget);
      expect(shown('Kick off — Napoli vs Bologna'), findsOneWidget);
      expect(shown('Predictions, reminders & teams'), findsOneWidget);
      expect(find.bySemanticsLabel('You are supporting Napoli. Change side.'), findsOneWidget);
    }

    // The halo loops while a take runs, so these pump rather than settle.
    Future<void> startTake(WidgetTester tester) async {
      await tester.tap(mic());
      await tester.pump();
      await tester.pump();
    }

    testWidgets('nothing leaves the screen from the first tap to the note being sent', (
      tester,
    ) async {
      final upload = Completer<UploadedFile>();
      uploads.answer = () => upload.future;
      await pumpRoom(tester, side: 'napoli');
      expect(shown('Up to 5s · Napoli fans hear it'), findsOneWidget);
      expectRoomIntact();
      final height = dockHeight(tester);

      await startTake(tester);
      expect(shown('Recording'), findsOneWidget);
      expect(shown('5s left · tap to send · Napoli fans hear it'), findsOneWidget);
      expect(shown('Up to 5s · Napoli fans hear it'), findsNothing);
      expectRoomIntact();
      expect(dockHeight(tester), height);

      await tester.pump(const Duration(milliseconds: 2400));
      expect(shown('3s left · tap to send · Napoli fans hear it'), findsOneWidget);
      expectRoomIntact();
      expect(dockHeight(tester), height);

      await tester.tap(stop());
      await tester.pump();
      await tester.pump();
      expect(shown('Sending…'), findsOneWidget);
      expect(shown('Napoli fans hear it'), findsOneWidget);
      expectRoomIntact();
      expect(dockHeight(tester), height);

      upload.complete(const UploadedFile(id: 'file-1', fileUrl: 'https://cdn.test/take.m4a'));
      await tester.pumpAndSettle();
      expect(shown('Tap to record'), findsOneWidget);
      expect(socket.emitted.where((e) => e.$1 == 'sport_message'), hasLength(1));
      expectRoomIntact();
      expect(dockHeight(tester), height);
    });

    testWidgets('a discarded take leaves the room as it was', (tester) async {
      await pumpRoom(tester, side: 'napoli');
      final height = dockHeight(tester);

      await startTake(tester);
      await tester.tap(find.bySemanticsLabel('Discard recording'));
      await tester.pumpAndSettle();

      expect(shown('Tap to record'), findsOneWidget);
      expect(uploads.uploads, isEmpty);
      expectRoomIntact();
      expect(dockHeight(tester), height);
    });

    testWidgets('a dropped connection swaps the status, not the prompt', (tester) async {
      await pumpRoom(tester, side: 'napoli');
      final height = dockHeight(tester);

      socket.serverDisconnect();
      await tester.pumpAndSettle();

      expect(shown('Reconnecting to the match room…'), findsOneWidget);
      expect(shown('Tap to record'), findsNothing);
      expectRoomIntact();
      expect(dockHeight(tester), height);
    });

    testWidgets('fits a 320dp phone', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpRoom(tester, side: 'napoli');
      final height = dockHeight(tester);

      await startTake(tester);
      expect(shown('5s left · tap to send · Napoli fans hear it'), findsOneWidget);
      expectRoomIntact();
      expect(dockHeight(tester), height);
    });

    // An overflow is reported as a test failure. The test font draws every
    // glyph a full em wide, so this is stricter than a real font.
    testWidgets('the dock fits 320dp at 2x text with a long club name', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final sent = Completer<String?>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [voiceRecorderFactoryProvider.overrideWithValue(FakeVoiceRecorder.new)],
          child: MaterialApp(
            theme: buildChummeTheme(),
            home: Scaffold(
              bottomNavigationBar: MatchComposer(
                accent: Colors.blue,
                sideName: 'Wolverhampton Wanderers',
                conversationPrompt: prompt,
                onSendVoice: (_) => sent.future,
              ),
            ),
          ),
        ),
      );
      final height = dockHeight(tester);
      expect(shown(prompt), findsOneWidget);

      await startTake(tester);
      expect(shown('Recording'), findsOneWidget);
      expect(shown(prompt), findsOneWidget);
      expect(dockHeight(tester), height);

      await tester.pump(const Duration(seconds: 1));
      await tester.tap(stop());
      await tester.pump();
      await tester.pump();
      expect(shown('Sending…'), findsOneWidget);
      expect(shown('Wolverhampton Wanderers fans hear it'), findsOneWidget);
      expect(shown(prompt), findsOneWidget);
      expect(dockHeight(tester), height);

      sent.complete(null);
      await tester.pumpAndSettle();
    });
  });
}
