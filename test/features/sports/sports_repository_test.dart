import 'dart:convert';
import 'dart:typed_data';

import 'package:chumme/features/sports/data/sports_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.bodies);

  final Map<String, Object?> bodies;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(bodies[options.uri.path]),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('fixtures send the local window as UTC instants and read items', () async {
    final adapter = _FakeAdapter({
      '/api/v1/sports/fixtures': {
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
      },
    });
    final repo = SportsRepository(Dio()..httpClientAdapter = adapter);
    final from = DateTime(2026, 10, 20);
    final fixtures = await repo.fixtures(from: from, to: from.add(const Duration(days: 7)));

    expect(fixtures.single.homeTeam.displayName, 'Home');
    expect(fixtures.single.league?.shortName, 'LG');
    final query = adapter.requests.single.queryParameters;
    expect(query['from'], from.toUtc().toIso8601String());
    expect(query.containsKey('leagueId'), isFalse); // "All" sends no filter
  });

  test('leagues read the data envelope', () async {
    final adapter = _FakeAdapter({
      '/api/v1/sports/leagues': {
        'success': true,
        'data': [
          {'id': 'epl', 'name': 'Premier League', 'abbreviation': ''},
        ],
      },
    });
    final leagues = await SportsRepository(Dio()..httpClientAdapter = adapter).leagues();
    expect(leagues.single.shortName, 'Premier League'); // no abbreviation: the name
  });
}
