import 'package:chumme/core/network/connectivity.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/providers/voice_playback.dart';
import 'package:chumme/features/sports/data/sport_models.dart';
import 'package:chumme/features/sports/data/sports_repository.dart';
import 'package:chumme/features/sports/screens/match_room_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../community/fake_room_socket.dart';
import '../community/fake_voice_player.dart';
import 'fake_sports_repository.dart';

void main() {
  late FakeSportsRepository repo;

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
          ensureRoomSocketProvider.overrideWithValue(() async => FakeRoomSocket(connected: true)),
          isOnlineProvider.overrideWithValue(const AsyncData(true)),
          voicePlayerFactoryProvider.overrideWithValue(FakeVoicePlayer.new),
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
}
