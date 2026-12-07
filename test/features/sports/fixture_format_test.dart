import 'dart:ui';

import 'package:chumme/features/sports/data/fixture_format.dart';
import 'package:chumme/features/sports/data/sport_models.dart';
import 'package:flutter_test/flutter_test.dart';

SportTeam team(String name, {String? id = 't', String? color, String? alt, String? abbr}) =>
    SportTeam(
      id: id,
      espnId: name,
      name: name,
      displayName: name,
      abbreviation: abbr ?? name.toUpperCase(),
      color: color,
      alternateColor: alt,
    );

SportFixture fixture({
  String id = 'f1',
  SportEventStatus status = SportEventStatus.scheduled,
  DateTime? at,
  String? clock,
  String home = 'Arsenal',
  String away = 'Napoli',
  String? venue,
}) => SportFixture(
  id: id,
  gameDate: at ?? DateTime(2026, 10, 20, 19, 45),
  status: status,
  homeScore: 1,
  awayScore: 0,
  clock: clock,
  homeTeam: team(home),
  awayTeam: team(away),
  venue: venue,
  league: const SportLeague(id: 'ucl', name: 'Champions League', abbreviation: 'UCL'),
);

void main() {
  test('status labels follow RN', () {
    expect(statusLabel(fixture()), '19:45');
    expect(statusLabel(fixture(status: SportEventStatus.inProgress, clock: " 67' ")), "67'");
    expect(statusLabel(fixture(status: SportEventStatus.inProgress)), 'LIVE');
    expect(statusLabel(fixture(status: SportEventStatus.halftime)), 'HT');
    expect(statusLabel(fixture(status: SportEventStatus.finalScore)), 'FT');
  });

  test('scores are hidden before kickoff and on postponed games', () {
    expect(fixture().hasScore, isFalse);
    expect(fixture(status: SportEventStatus.postponed).hasScore, isFalse);
    expect(fixture(status: SportEventStatus.halftime).hasScore, isTrue);
  });

  test('listener counts', () {
    expect(formatListenerCount(999), '999');
    expect(formatListenerCount(1234), '1.2k');
    expect(formatListenerCount(12345), '12k');
  });

  test('search matches teams by name or abbreviation, league and venue', () {
    final f = fixture(venue: 'Emirates Stadium');
    expect(matchesQuery(f, 'ars'), isTrue);
    expect(matchesQuery(f, 'NAP'), isTrue);
    expect(matchesQuery(f, 'champions'), isTrue);
    expect(matchesQuery(f, 'emirates'), isTrue);
    expect(matchesQuery(f, 'bayern'), isFalse);
    expect(matchesQuery(f, '  '), isTrue);
  });

  test('sections: live first, then by local day with Today/Tomorrow', () {
    final now = DateTime(2026, 10, 20, 12);
    final sections = fixtureSections([
      fixture(id: 'later', at: DateTime(2026, 10, 22, 20)),
      fixture(id: 'live', status: SportEventStatus.inProgress, at: DateTime(2026, 10, 20, 11)),
      fixture(id: 'tonight', at: DateTime(2026, 10, 20, 21)),
      fixture(id: 'tomorrow', at: DateTime(2026, 10, 21, 18)),
    ], now: now);
    expect(sections.map((s) => s.title), ['Live Now', 'Thursday, Oct 22', 'Today', 'Tomorrow']);
    expect(sections.first.isLive, isTrue);
    expect(sections.first.fixtures.single.id, 'live');
  });

  test('day tabs: recent results, today (live, later, final), upcoming', () {
    final now = DateTime(2026, 10, 20, 12);
    final all = [
      fixture(id: 'yday', status: SportEventStatus.finalScore, at: DateTime(2026, 10, 19, 20)),
      fixture(id: 'overnight', status: SportEventStatus.inProgress, at: DateTime(2026, 10, 19, 23)),
      fixture(id: 'done', status: SportEventStatus.finalScore, at: DateTime(2026, 10, 20, 9)),
      fixture(id: 'tonight', at: DateTime(2026, 10, 20, 21)),
      fixture(id: 'tomorrow', at: DateTime(2026, 10, 21, 18)),
    ];
    List<String> ids(FixtureDay d) => fixturesOn(d, all, now: now).map((f) => f.id).toList();
    expect(ids(FixtureDay.recent), ['yday', 'overnight', 'done', 'tonight']);
    expect(ids(FixtureDay.today), ['overnight', 'done', 'tonight']);
    expect(ids(FixtureDay.upcoming), ['tomorrow']);
    expect(daySections(FixtureDay.today, all, now: now).map((s) => s.title), [
      'Live Now',
      'Later Today',
      'Final',
    ]);
  });

  group('side colours', () {
    const fallback = (home: Color(0xFFFF0000), away: Color(0xFF00FF00));

    test('distinct primaries are kept, lifted to read on dark', () {
      final sides = resolveSideColors(
        team('Napoli', color: '12a0d7'),
        team('Arsenal', color: 'ef0107'),
        fallback: fallback,
      );
      expect(sides.home, isNot(fallback.home));
      expect(sides.home.computeLuminance(), greaterThanOrEqualTo(0.2 - 1e-3));
    });

    test('a clash falls back to the away alternate colour', () {
      final sides = resolveSideColors(
        team('Dortmund', color: 'fde100'),
        team('Villarreal', color: 'ffe667', alt: '005187'),
        fallback: fallback,
      );
      expect(sides.away.b, greaterThan(sides.away.r)); // the blue alternate
    });

    test('no colours at all uses the fallback pair', () {
      final sides = resolveSideColors(team('A'), team('B'), fallback: fallback);
      expect(sides, fallback);
    });
  });

  test('fixtures parse defensively; ESPN-only ones are not synced', () {
    final f = SportFixture.fromJson({
      'id': 'espn:401',
      'gameDate': '2026-10-20T18:45:00.000Z',
      'status': 'IN_PROGRESS',
      'homeScore': 2,
      'homeTeam': {'id': null, 'espnId': '1', 'displayName': 'Home', 'abbreviation': 'HOM'},
      'awayTeam': {'id': 'abc', 'espnId': '2', 'name': 'Away'},
    });
    expect(f.isSynced, isFalse);
    expect(f.isLive, isTrue);
    expect((f.homeScore, f.awayScore), (2, 0));
    expect(f.homeTeam.id, isNull);
    expect(f.awayTeam.displayName, 'Away');
    expect(f.league, isNull);
    expect(f.roomParticipantCount, isNull);
  });
}
