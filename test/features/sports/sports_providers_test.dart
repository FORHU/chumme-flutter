import 'package:chumme/features/sports/data/sport_models.dart';
import 'package:chumme/features/sports/data/sports_repository.dart';
import 'package:chumme/features/sports/providers/sports_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixture_cycle_test.dart' show game;

class _AllLeagues extends SelectedLeague {
  @override
  Future<String?> build() async => null;
}

class _Fixtures extends SportsRepository {
  _Fixtures() : super(Dio());

  List<SportFixture> games = [];
  final windows = <({DateTime? from, DateTime? to, int? limit})>[];
  bool fail = false;

  @override
  Future<List<SportFixture>> fixtures({
    DateTime? from,
    DateTime? to,
    String? leagueId,
    String? teamId,
    int? limit,
    bool followedOnly = false,
  }) async {
    windows.add((from: from, to: to, limit: limit));
    if (fail) throw StateError('Offline');
    return games;
  }
}

void main() {
  testWidgets('loads a week of results and replaces them when a game starts', (tester) async {
    final repo = _Fixtures();
    final now = DateTime.now();
    final previous = game('previous', now.subtract(const Duration(days: 3)));
    repo.games = [previous];
    final container = ProviderContainer(
      overrides: [
        selectedLeagueProvider.overrideWith(_AllLeagues.new),
        sportsRepositoryProvider.overrideWithValue(repo),
      ],
    );
    try {
      container.listen(fixturesProvider, (_, _) {});
      await tester.pump();
      expect((await container.read(fixturesProvider.future)).single.id, 'previous');
      final window = repo.windows.single;
      expect(
        now.difference(window.from!).inMilliseconds,
        closeTo(const Duration(days: 7).inMilliseconds, 1000),
      );
      expect(window.limit, 1000);
      expect(window.to!.isAfter(now), isTrue);

      repo.games = [previous, game('new', now, status: SportEventStatus.inProgress)];
      await tester.pump(liveRefreshInterval);
      await tester.pump();
      expect((await container.read(fixturesProvider.future)).map((game) => game.id), ['new']);
      expect(repo.windows.length, 2);
    } finally {
      container.dispose();
    }
  });

  testWidgets('keeps refreshing after a failed request between games', (tester) async {
    final repo = _Fixtures()..fail = true;
    final container = ProviderContainer(
      overrides: [
        selectedLeagueProvider.overrideWith(_AllLeagues.new),
        sportsRepositoryProvider.overrideWithValue(repo),
      ],
    );
    try {
      container.listen(fixturesProvider, (_, _) {});
      await expectLater(container.read(fixturesProvider.future), throwsStateError);
      repo
        ..fail = false
        ..games = [game('result', DateTime.now().subtract(const Duration(days: 2)))];
      await tester.pump(liveRefreshInterval);
      await tester.pump();
      expect((await container.read(fixturesProvider.future)).single.id, 'result');
    } finally {
      container.dispose();
    }
  });
}
