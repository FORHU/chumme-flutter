import 'package:chumme/features/sports/data/sport_message.dart';
import 'package:chumme/features/sports/data/sport_models.dart';
import 'package:chumme/features/sports/data/sports_repository.dart';
import 'package:dio/dio.dart';

/// Serves [fixtureList] and [pages] (newest page first) without a network.
/// Every message request is recorded in [messageCalls] as `before` or
/// `latest`.
class FakeSportsRepository extends SportsRepository {
  FakeSportsRepository() : super(Dio());

  List<SportFixture> fixtureList = [];
  SportMessagePage latest = (items: const [], hasMore: false, nextCursor: null);
  final older = <String, SportMessagePage>{};
  final messageCalls = <String>[];

  @override
  Future<List<SportFixture>> fixtures({
    DateTime? from,
    DateTime? to,
    String? leagueId,
    String? teamId,
    int? limit,
    bool followedOnly = false,
  }) async => fixtureList;

  @override
  Future<SportMessagePage> matchMessages(String eventId, {int? limit, String? before}) async {
    messageCalls.add(before ?? 'latest');
    return before == null ? latest : older[before]!;
  }
}

SportFixture fixture({
  String id = 'ev1',
  SportEventStatus status = SportEventStatus.inProgress,
  int home = 0,
  int away = 0,
  String? clock = "12'",
}) => SportFixture(
  id: id,
  gameDate: DateTime(2026, 10, 23, 20),
  status: status,
  homeScore: home,
  awayScore: away,
  clock: clock,
  roomParticipantCount: 42,
  homeTeam: const SportTeam(
    id: 'napoli',
    espnId: '1',
    name: 'Napoli',
    displayName: 'Napoli',
    abbreviation: 'NAP',
    color: '12a0d7',
  ),
  awayTeam: const SportTeam(
    id: 'bologna',
    espnId: '2',
    name: 'Bologna',
    displayName: 'Bologna',
    abbreviation: 'BOL',
    color: 'a21c26',
  ),
);

/// A fan's voice note for [team], or the bot's line when [system] is set.
SportMessage sportMsg(
  String id, {
  String? team,
  String? system,
  int minute = 0,
  String author = 'fan',
}) => SportMessage(
  id: id,
  sportEventId: 'ev1',
  sportTeamId: system == null ? team : null,
  isSystem: system != null,
  content: system,
  createdAt: DateTime(2026, 10, 23, 20, minute),
  author: SportMessageAuthor(id: author, username: author),
);
