import 'package:chumme/features/sports/data/sports_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

void main() {
  test('fixtures send the local window as UTC instants and read items', () async {
    final adapter = FakeHttp({
      'GET /api/v1/sports/fixtures': reply({
        'success': true,
        'count': 1,
        'items': [
          {
            'id': 'f1',
            'gameDate': '2026-10-20T19:00:00Z',
            'status': 'SCHEDULED',
            'homeTeam': {'id': 'h', 'displayName': 'Home'},
            'awayTeam': {'id': 'a', 'displayName': 'Away'},
            'league': {'id': 'l', 'name': 'League', 'abbreviation': 'LG'},
          },
        ],
      }),
    });
    final repo = SportsRepository(adapter.dio());
    final from = DateTime(2026, 10, 20);
    final fixtures = await repo.fixtures(from: from, to: from.add(const Duration(days: 7)));

    expect(fixtures.single.homeTeam.displayName, 'Home');
    expect(fixtures.single.league?.shortName, 'LG');
    final query = adapter.requests.single.queryParameters;
    expect(query['from'], from.toUtc().toIso8601String());
    expect(query.containsKey('leagueId'), isFalse); // "All" sends no filter
  });

  test('leagues read the data envelope', () async {
    final adapter = FakeHttp({
      'GET /api/v1/sports/leagues': reply({
        'success': true,
        'data': [
          {'id': 'epl', 'name': 'Premier League', 'abbreviation': ''},
        ],
      }),
    });
    final leagues = await SportsRepository(adapter.dio()).leagues();
    expect(leagues.single.shortName, 'Premier League'); // no abbreviation: the name
  });
}
