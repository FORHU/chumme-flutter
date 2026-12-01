import 'package:chumme/features/sports/data/fixture_cycle.dart';
import 'package:chumme/features/sports/data/fixture_format.dart';
import 'package:chumme/features/sports/data/sport_models.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
