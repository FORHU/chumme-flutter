import 'sport_models.dart';

/// Results remain available for seven days from kickoff, until a newer local
/// matchday in the same league starts. Games on one matchday stay together.
const fixtureRetention = Duration(days: 7);

List<SportFixture> cycleFixtures(List<SportFixture> fixtures, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final cutoff = current.subtract(fixtureRetention);
  final latestMatchday = <String, DateTime>{};

  DateTime matchday(SportFixture fixture) {
    final date = fixture.gameDate.toLocal();
    return DateTime(date.year, date.month, date.day);
  }

  // Missing league metadata must not let an unrelated match clear a result.
  String leagueKey(SportFixture fixture) => fixture.league?.id ?? 'fixture:${fixture.id}';

  for (final fixture in fixtures) {
    // A scheduled, delayed or postponed kickoff does not begin a new cycle.
    if ((!fixture.isLive && !fixture.isFinished) || fixture.gameDate.isAfter(current)) {
      continue;
    }
    final key = leagueKey(fixture);
    final day = matchday(fixture);
    if (latestMatchday[key] == null || day.isAfter(latestMatchday[key]!)) {
      latestMatchday[key] = day;
    }
  }

  return fixtures.where((fixture) {
    if (fixture.isLive) return true;
    if (!fixture.gameDate.isAfter(cutoff)) return false;
    if (!fixture.isFinished) return true;
    return matchday(fixture) == latestMatchday[leagueKey(fixture)];
  }).toList();
}
