import 'package:chumme/app/router.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/push/push_routing.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/sports/data/sport_engagement.dart';
import 'package:chumme/features/sports/data/sport_models.dart';
import 'package:chumme/features/sports/data/sports_repository.dart';
import 'package:chumme/features/sports/providers/sport_engagement_providers.dart';
import 'package:chumme/features/sports/providers/sports_providers.dart';
import 'package:chumme/features/sports/screens/sports_screen.dart';
import 'package:chumme/features/sports/widgets/follow_teams_sheet.dart';
import 'package:chumme/features/sports/widgets/match_tools_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import 'fake_sports_repository.dart';

class _Sports extends FakeSportsRepository {
  List<SportTeam> followed = [];
  String? pick;
  bool open = true;
  bool failFollow = false;
  bool failPersonalFixtures = false;
  final changes = <String>[];

  @override
  Future<List<SportFixture>> fixtures({
    DateTime? from,
    DateTime? to,
    String? leagueId,
    String? teamId,
    int? limit,
    bool followedOnly = false,
  }) async {
    if (followedOnly && failPersonalFixtures) throw StateError('offline');
    return fixtureList;
  }

  @override
  Future<List<SportTeam>> followedTeams() async => [...followed];

  @override
  Future<List<SportLeague>> leagues() async => const [
    SportLeague(id: 'league', name: 'Serie A', abbreviation: 'SA'),
  ];

  @override
  Future<List<SportTeam>> teams(String leagueId) async => [fixture().homeTeam, fixture().awayTeam];

  @override
  Future<void> followTeam(String teamId, {required bool follow}) async {
    if (failFollow) throw StateError('offline');
    changes.add('$teamId:$follow');
    followed.removeWhere((team) => team.id == teamId);
    if (follow) {
      followed.add(
        [fixture().homeTeam, fixture().awayTeam].firstWhere((team) => team.id == teamId),
      );
    }
  }

  @override
  Future<SportEngagement> engagement(String eventId) async => SportEngagement(
    predictionsOpen: open,
    drawAllowed: true,
    remindersAvailable: false,
    myPrediction: pick,
    votes: {
      'HOME': pick == 'HOME' ? 1 : 0,
      'AWAY': pick == 'AWAY' ? 1 : 0,
      'DRAW': pick == 'DRAW' ? 1 : 0,
    },
  );

  @override
  Future<SportEngagement> predict(String eventId, String choice) async {
    changes.add('prediction:$choice');
    pick = choice;
    return engagement(eventId);
  }
}

SportFixture _upcoming() {
  final base = fixture();
  return SportFixture(
    id: 'ev1',
    gameDate: DateTime.now().add(const Duration(hours: 1)),
    status: SportEventStatus.scheduled,
    homeScore: 0,
    awayScore: 0,
    homeTeam: base.homeTeam,
    awayTeam: base.awayTeam,
  );
}

class _AllLeagues extends SelectedLeague {
  @override
  Future<String?> build() async => null;
}

void main() {
  const user = AppUser(id: 'fan', email: 'fan@example.test', username: 'fan', name: 'Fan');

  Future<void> openSheet(WidgetTester tester, _Sports repository, {bool teams = false}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(user),
          sportsRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          theme: buildChummeTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => teams
                    ? showFollowTeamsSheet(context)
                    : showMatchToolsSheet(context, _upcoming()),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  test('personal fixture requests apply the followed-only filter on the server', () async {
    final http = FakeHttp({
      'GET /api/v1/sports/fixtures': reply({'items': []}),
    });
    await SportsRepository(http.dio()).fixtures(followedOnly: true, limit: 1000);
    expect(http.requests.single.queryParameters['followedOnly'], true);
    expect(http.requests.single.queryParameters['limit'], 1000);
  });

  test('follow, prediction and reminder API calls send explicit choices and intervals', () async {
    final http = FakeHttp({
      'GET /api/v1/sports/following': reply({
        'teams': [
          {'id': 'home', 'name': 'Home'},
        ],
      }),
      'PUT /api/v1/sports/teams/home/follow': reply({'followed': true}),
      'DELETE /api/v1/sports/teams/home/follow': reply({'followed': false}),
      'PUT /api/v1/sports/fixtures/match/prediction': reply({
        'myPrediction': 'HOME',
        'votes': {'HOME': 1},
      }),
      'PUT /api/v1/sports/fixtures/match/reminder': reply({
        'reminder': {'minutesBefore': 10, 'status': 'pending'},
      }),
      'DELETE /api/v1/sports/fixtures/match/reminder': reply({'reminder': null}),
    });
    final repository = SportsRepository(http.dio());
    expect((await repository.followedTeams()).single.id, 'home');
    await repository.followTeam('home', follow: true);
    await repository.followTeam('home', follow: false);
    expect((await repository.predict('match', 'HOME')).totalVotes, 1);
    expect(http.requests.last.data, {'choice': 'HOME'});
    expect((await repository.remind('match', 10)).reminderMinutes, 10);
    expect(http.requests.last.data, {'minutesBefore': 10});
    await repository.cancelReminder('match');
    expect(http.requests.last.method, 'DELETE');
  });

  test('kickoff notifications open the correct match and stay quiet when it is already open', () {
    final data = {'type': 'sport_kickoff', 'eventId': 'match'};
    expect(pushLocation(data), Routes.matchRoomLocation('match'));
    expect(isPushForOpenChat(data, Uri.parse(Routes.matchRoomLocation('match'))), isTrue);
    expect(isPushForOpenChat(data, Uri.parse(Routes.matchRoomLocation('other'))), isFalse);
    expect(pushLocation({'type': 'sport_kickoff'}), isNull);
  });

  test('voice prompts change with the match phase', () {
    expect(matchVoicePrompt(_upcoming()), contains('Who wins'));
    expect(matchVoicePrompt(fixture()), contains('biggest moment'));
    expect(matchVoicePrompt(fixture(status: SportEventStatus.halftime)), contains('second half'));
    expect(
      matchVoicePrompt(fixture(status: SportEventStatus.finalScore)),
      contains('changed the game'),
    );
  });

  testWidgets('fans can follow and unfollow a club from the team chooser', (tester) async {
    final repository = _Sports();
    await openSheet(tester, repository, teams: true);
    await tester.tap(find.byTooltip('Follow Napoli'));
    await tester.pumpAndSettle();
    expect(repository.changes, ['napoli:true']);
    expect(find.byTooltip('Unfollow Napoli'), findsOneWidget);
    await tester.tap(find.byTooltip('Unfollow Napoli'));
    await tester.pumpAndSettle();
    expect(repository.changes, ['napoli:true', 'napoli:false']);
  });

  testWidgets('changing a pick updates the fan vote and does not add a second vote', (
    tester,
  ) async {
    final repository = _Sports();
    await openSheet(tester, repository);
    await tester.tap(find.text('NAP · 0'));
    await tester.pumpAndSettle();
    expect(find.text('NAP · 1'), findsOneWidget);
    expect(find.text('1 prediction'), findsOneWidget);
    await tester.tap(find.text('BOL · 0'));
    await tester.pumpAndSettle();
    expect(find.text('BOL · 1'), findsOneWidget);
    expect(find.text('NAP · 0'), findsOneWidget);
    expect(find.text('1 prediction'), findsOneWidget);
  });

  testWidgets('closed predictions cannot be changed and unavailable reminders are explained', (
    tester,
  ) async {
    final repository = _Sports()..open = false;
    await openSheet(tester, repository);
    final home = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'NAP · 0'));
    expect(home.onSelected, isNull);
    expect(find.text('Kickoff notifications are temporarily unavailable.'), findsOneWidget);
    expect(repository.changes, isEmpty);
  });

  testWidgets('My teams never shows unrelated cached fixtures after a failed refresh', (
    tester,
  ) async {
    final base = fixture();
    final repository = _Sports();
    repository.followed = [base.homeTeam];
    SportFixture live(String id, SportTeam home, SportTeam away) => SportFixture(
      id: id,
      gameDate: DateTime.now(),
      status: SportEventStatus.inProgress,
      homeScore: 0,
      awayScore: 0,
      homeTeam: home,
      awayTeam: away,
    );
    repository.fixtureList = [
      live('my-game', base.homeTeam, base.awayTeam),
      live(
        'other-game',
        const SportTeam(
          id: 'lazio',
          espnId: '3',
          name: 'Lazio',
          displayName: 'Lazio',
          abbreviation: 'LAZ',
        ),
        const SportTeam(
          id: 'roma',
          espnId: '4',
          name: 'Roma',
          displayName: 'Roma',
          abbreviation: 'ROM',
        ),
      ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(user),
          sportsRepositoryProvider.overrideWithValue(repository),
          selectedLeagueProvider.overrideWith(_AllLeagues.new),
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
    expect(find.text('Lazio'), findsOneWidget);
    repository.failPersonalFixtures = true;
    await tester.tap(find.text('My teams'));
    await tester.pump();
    await container.read(followedTeamsProvider.future);
    await tester.pump();
    await expectLater(container.read(fixturesProvider.future), throwsStateError);
    await tester.pump();
    expect(find.text('Lazio'), findsNothing);
    expect(find.text('Napoli'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
