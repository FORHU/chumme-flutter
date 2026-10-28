import 'sport_models.dart';

/// Design-preview data for the Sports tab, used only when the app is run with
/// `--dart-define=SPORTS_DUMMY=true`. Never reached in a normal build.
const sportsDummyEnabled = bool.fromEnvironment('SPORTS_DUMMY');

const _epl = SportLeague(id: 'dummy-epl', name: 'English Premier League', abbreviation: 'EPL');
const _liga = SportLeague(id: 'dummy-liga', name: 'La Liga', abbreviation: 'LALIGA');
const _serieA = SportLeague(id: 'dummy-seriea', name: 'Italian Serie A', abbreviation: 'SERIE A');

const dummyLeagues = [_epl, _liga, _serieA];

/// [espnId] is the real ESPN soccer team id, which is also the filename of the
/// crest on ESPN's CDN.
SportTeam _team(String espnId, String name, String abbr, String color) => SportTeam(
  id: 'dummy-team-$espnId',
  espnId: espnId,
  name: name,
  displayName: name,
  abbreviation: abbr,
  logoUrl: 'https://a.espncdn.com/i/teamlogos/soccer/500/$espnId.png',
  color: color,
);

/// Fixtures spread around the current moment so Yesterday, Today and Upcoming
/// all have something, including live, halftime, final and postponed cards.
List<SportFixture> dummyFixtures() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  DateTime at(int dayOffset, int hour, [int minute = 0]) =>
      today.add(Duration(days: dayOffset, hours: hour, minutes: minute));

  final arsenal = _team('359', 'Arsenal', 'ARS', 'EF0107');
  final chelsea = _team('363', 'Chelsea', 'CHE', '034694');
  final liverpool = _team('364', 'Liverpool', 'LIV', 'C8102E');
  final city = _team('382', 'Manchester City', 'MCI', '6CABDD');
  final spurs = _team('367', 'Tottenham Hotspur', 'TOT', '132257');
  final united = _team('360', 'Manchester United', 'MUN', 'DA291C');
  final real = _team('86', 'Real Madrid', 'RMA', 'FEBE10');
  final barca = _team('83', 'Barcelona', 'BAR', 'A50044');
  final atleti = _team('1068', 'Atlético Madrid', 'ATM', 'CB3524');
  final sevilla = _team('243', 'Sevilla', 'SEV', 'D4021D');
  final inter = _team('110', 'Inter Milan', 'INT', '0068A8');
  final milan = _team('103', 'AC Milan', 'MIL', 'FB090B');
  final juve = _team('111', 'Juventus', 'JUV', '000000');
  final napoli = _team('114', 'Napoli', 'NAP', '12A0D7');

  SportFixture f(
    String id,
    DateTime date,
    SportEventStatus status,
    SportLeague league,
    SportTeam home,
    SportTeam away, {
    int homeScore = 0,
    int awayScore = 0,
    String? detail,
    String? clock,
    String? venue,
    String? broadcast,
    int? room,
  }) => SportFixture(
    id: 'dummy-$id',
    gameDate: date,
    status: status,
    statusDetail: detail,
    clock: clock,
    homeScore: homeScore,
    awayScore: awayScore,
    venue: venue,
    broadcast: broadcast,
    league: league,
    homeTeam: home,
    awayTeam: away,
    roomParticipantCount: room,
  );

  return [
    // Yesterday
    f(
      'y1',
      at(-1, 15),
      SportEventStatus.finalScore,
      _epl,
      spurs,
      united,
      homeScore: 2,
      awayScore: 2,
      detail: 'FT',
      venue: 'Tottenham Hotspur Stadium',
      room: 41,
    ),
    f(
      'y2',
      at(-1, 17, 30),
      SportEventStatus.finalScore,
      _liga,
      atleti,
      sevilla,
      homeScore: 3,
      awayScore: 1,
      detail: 'FT',
      venue: 'Metropolitano',
      room: 18,
    ),
    f(
      'y3',
      at(-1, 20, 45),
      SportEventStatus.finalScore,
      _serieA,
      juve,
      napoli,
      homeScore: 1,
      awayScore: 1,
      detail: 'FT (pens)',
      venue: 'Allianz Stadium',
      room: 63,
    ),
    // Today
    f(
      't1',
      now.subtract(const Duration(minutes: 63)),
      SportEventStatus.inProgress,
      _epl,
      arsenal,
      chelsea,
      homeScore: 1,
      awayScore: 0,
      clock: "62'",
      detail: '2nd Half',
      venue: 'Emirates Stadium',
      broadcast: 'USA Net',
      room: 212,
    ),
    f(
      't2',
      now.subtract(const Duration(minutes: 50)),
      SportEventStatus.halftime,
      _liga,
      real,
      barca,
      homeScore: 2,
      awayScore: 2,
      clock: "45'",
      detail: 'Halftime',
      venue: 'Santiago Bernabéu',
      broadcast: 'ESPN+',
      room: 540,
    ),
    f(
      't3',
      at(0, now.hour + 3),
      SportEventStatus.scheduled,
      _epl,
      liverpool,
      city,
      venue: 'Anfield',
      broadcast: 'NBC',
      room: 7,
    ),
    f(
      't4',
      at(0, 23),
      SportEventStatus.scheduled,
      _serieA,
      inter,
      milan,
      venue: 'San Siro',
      broadcast: 'CBS',
    ),
    // Upcoming
    f(
      'u1',
      at(1, 14, 30),
      SportEventStatus.scheduled,
      _epl,
      chelsea,
      liverpool,
      venue: 'Stamford Bridge',
      broadcast: 'Peacock',
    ),
    f(
      'u2',
      at(1, 19),
      SportEventStatus.postponed,
      _liga,
      sevilla,
      real,
      detail: 'Postponed',
      venue: 'Ramón Sánchez-Pizjuán',
    ),
    f(
      'u3',
      at(2, 16),
      SportEventStatus.scheduled,
      _epl,
      city,
      arsenal,
      venue: 'Etihad Stadium',
      broadcast: 'USA Net',
      room: 3,
    ),
    f(
      'u4',
      at(3, 20, 45),
      SportEventStatus.scheduled,
      _serieA,
      napoli,
      inter,
      venue: 'Diego Armando Maradona',
    ),
    f(
      'u5',
      at(5, 18),
      SportEventStatus.scheduled,
      _liga,
      barca,
      atleti,
      venue: 'Estadi Olímpic',
      broadcast: 'ESPN+',
    ),
    f(
      'u6',
      at(6, 15),
      SportEventStatus.scheduled,
      _epl,
      united,
      spurs,
      venue: 'Old Trafford',
      broadcast: 'NBC',
    ),
  ];
}
