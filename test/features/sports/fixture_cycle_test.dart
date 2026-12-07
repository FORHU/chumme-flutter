import 'package:chumme/features/sports/data/fixture_cycle.dart';
import 'package:chumme/features/sports/data/fixture_format.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/sports/data/sports_repository.dart';
import 'package:chumme/features/sports/providers/sports_providers.dart';
import 'package:chumme/features/sports/screens/sports_screen.dart';
import 'package:chumme/features/sports/data/sport_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_sports_repository.dart';

class _AllLeagues extends SelectedLeague {
  @override
  Future<String?> build() async => null;
}

class _HistoryRepository extends FakeSportsRepository {
  @override
  Future<List<SportLeague>> leagues() async => [];
}

SportFixture game(
  String id,
  DateTime at, {
  String? league = 'league',
  SportEventStatus status = SportEventStatus.finalScore,
}) => SportFixture.fromJson({
  'id': id,
  'gameDate': at.toUtc().toIso8601String(),
  'homeTeam': {'id': 'home', 'displayName': 'Home'},
  'awayTeam': {'id': 'away', 'displayName': 'Away'},
  'status': switch (status) {
    SportEventStatus.finalScore => 'FINAL',
    SportEventStatus.inProgress => 'IN_PROGRESS',
    SportEventStatus.halftime => 'HALFTIME',
    SportEventStatus.postponed => 'POSTPONED',
    SportEventStatus.delayed => 'DELAYED',
    _ => 'SCHEDULED',
  },
  if (league != null) 'league': {'id': league, 'name': league},
});

void main() {
  final now = DateTime(2026, 12, 1, 12);
  List<String> ids(List<SportFixture> games, {DateTime? at}) =>
      cycleFixtures(games, now: at ?? now).map((game) => game.id).toList();

  test('last matchday stays visible on quiet days, for less than seven days', () {
    final games = [game('result', now.subtract(const Duration(days: 6)))];
    expect(ids(games), ['result']);
    expect(ids(games, at: now.add(const Duration(days: 1))), isEmpty);
  });

  test('a result expires at exactly seven days, including at midnight', () {
    final kickoff = DateTime(2026, 11, 24);
    final games = [game('result', kickoff)];
    final expiry = kickoff.add(fixtureRetention);
    expect(ids(games, at: expiry.subtract(const Duration(microseconds: 1))), ['result']);
    expect(ids(games, at: expiry), isEmpty);
  });

  test('new matchday replaces results only in its own league', () {
    final games = [
      game('old-a', now.subtract(const Duration(days: 3)), league: 'a'),
      game('old-b', now.subtract(const Duration(days: 2)), league: 'b'),
      game('new-a', now, league: 'a', status: SportEventStatus.inProgress),
    ];
    expect(ids(games), ['old-b', 'new-a']);
  });

  test('scheduled, postponed and delayed games do not replace results', () {
    final games = [
      game('result', now.subtract(const Duration(days: 2))),
      game('scheduled', now, status: SportEventStatus.scheduled),
      game('postponed', now, status: SportEventStatus.postponed),
      game('delayed', now, status: SportEventStatus.delayed),
    ];
    expect(ids(games), ['result', 'scheduled', 'postponed', 'delayed']);
  });

  test('games in one local matchday stay together despite staggered starts', () {
    final games = [
      game('early-final', DateTime(2026, 12, 1, 8)),
      game('late-live', now, status: SportEventStatus.inProgress),
      game('tonight', DateTime(2026, 12, 1, 20), status: SportEventStatus.scheduled),
    ];
    expect(ids(games), ['early-final', 'late-live', 'tonight']);
  });

  test('the new result starts the next retention cycle, then is replaced again', () {
    final first = game('first', now.subtract(const Duration(days: 3)));
    final second = game('second', now);
    final nextWeek = now.add(const Duration(days: 6));
    expect(ids([first, second], at: nextWeek), ['second']);
    final third = game('third', nextWeek, status: SportEventStatus.halftime);
    expect(ids([first, second, third], at: nextWeek), ['third']);
  });

  test('ongoing overnight games remain visible when a new matchday starts', () {
    final games = [
      game('overnight', now.subtract(const Duration(days: 1)), status: SportEventStatus.inProgress),
      game('today', now, status: SportEventStatus.halftime),
    ];
    expect(ids(games), ['overnight', 'today']);
  });

  test('missing league metadata cannot replace another game', () {
    final games = [
      game('unknown-result', now.subtract(const Duration(days: 2)), league: null),
      game('unknown-live', now, league: null, status: SportEventStatus.inProgress),
    ];
    expect(ids(games), ['unknown-result', 'unknown-live']);
  });

  test('Recent excludes expired results and unplayed games', () {
    final games = [
      game('expired', now.subtract(fixtureRetention)),
      game('recent', now.subtract(const Duration(days: 6))),
      game('today', now),
      game('overdue', now.subtract(const Duration(days: 1)), status: SportEventStatus.scheduled),
      game('postponed', now.subtract(const Duration(days: 1)), status: SportEventStatus.postponed),
    ];
    final recent = fixturesOn(FixtureDay.recent, games, now: now);
    expect(recent.map((game) => game.id), ['recent', 'today']);
    expect(daySections(FixtureDay.recent, games, now: now).map((section) => section.title), [
      'Wednesday, Nov 25',
      'Today',
    ]);
  });

  test('Latest includes retained results, current games, and today’s schedule', () {
    final games = [
      game('previous', now.subtract(const Duration(days: 3))),
      game('live', now, status: SportEventStatus.inProgress),
      game('scheduled', now.add(const Duration(hours: 2)), status: SportEventStatus.scheduled),
      game('tomorrow', now.add(const Duration(days: 1)), status: SportEventStatus.scheduled),
    ];
    expect(fixturesOn(FixtureDay.recent, games, now: now).map((f) => f.id), [
      'previous',
      'live',
      'scheduled',
    ]);
  });

  test('empty refreshes keep the last matchday until seven-day expiry', () {
    final retained = RetainedFixtureWindow();
    final result = game('result', now.subtract(const Duration(days: 6)));
    expect(retained.merge([result], now: now).map((f) => f.id), ['result']);
    expect(retained.merge([], now: now).map((f) => f.id), ['result']);
    expect(retained.merge([], now: now.add(const Duration(days: 1))), isEmpty);
  });

  test('partial refreshes replace only the started league and do not revive its old cycle', () {
    final retained = RetainedFixtureWindow();
    retained.merge([
      game('old-a', now.subtract(const Duration(days: 3)), league: 'a'),
      game('old-b', now.subtract(const Duration(days: 2)), league: 'b'),
    ], now: now);
    expect(
      retained
          .merge([game('new-a', now, league: 'a', status: SportEventStatus.inProgress)], now: now)
          .map((f) => f.id),
      ['old-b', 'new-a'],
    );
    expect(retained.merge([], now: now).map((f) => f.id), ['old-b', 'new-a']);
  });

  test('provider-to-database identity changes update the same retained match', () {
    final retained = RetainedFixtureWindow();
    SportFixture parsed(String id, {String? espnId, int score = 0}) => SportFixture.fromJson({
      'id': id,
      'espnId': ?espnId,
      'gameDate': now.toIso8601String(),
      'status': 'IN_PROGRESS',
      'homeScore': score,
      'homeTeam': <String, dynamic>{},
      'awayTeam': <String, dynamic>{},
    });
    retained.merge([parsed('espn:12345')], now: now);
    final merged = retained.merge([parsed('local-id', espnId: '12345', score: 2)], now: now);
    expect(merged.single.id, 'local-id');
    expect(merged.single.homeScore, 2);
  });

  testWidgets('Sports opens on retained results and keeps another league when a new game starts', (
    tester,
  ) async {
    final current = DateTime.now();
    final repo = _HistoryRepository()
      ..fixtureList = [
        game('old-a', current.subtract(const Duration(days: 3)), league: 'a'),
        game('old-b', current.subtract(const Duration(days: 2)), league: 'b'),
      ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          selectedLeagueProvider.overrideWith(_AllLeagues.new),
          sportsRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(theme: buildChummeTheme(), home: const SportsScreen()),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SportsScreen)),
      listen: false,
    );
    await container.read(fixturesProvider.future);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Latest'), findsOneWidget);
    expect(find.byKey(const ValueKey('old-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('old-b')), findsOneWidget);
    repo.fixtureList = [game('new-a', current, league: 'a', status: SportEventStatus.inProgress)];
    container.invalidate(fixturesProvider);
    await container.read(fixturesProvider.future);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('old-a')), findsNothing);
    expect(find.byKey(const ValueKey('old-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('new-a')), findsOneWidget);
    repo.fixtureList = [];
    container.invalidate(fixturesProvider);
    await container.read(fixturesProvider.future);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('old-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('new-a')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
