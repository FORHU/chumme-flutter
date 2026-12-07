import '../../../core/api/json.dart';

/// Sports fixtures and match-room messages. Port of the types in RN
/// `services/api/sports.service.ts`, which mirror `GET /api/v1/sports/*`.
/// Fields the API doesn't select are absent here too.

/// Prisma's `SportEventStatus`.
enum SportEventStatus {
  scheduled,
  inProgress,
  halftime,
  finalScore,
  postponed,
  cancelled,
  delayed,
  posted,
  unknown;

  static SportEventStatus parse(Object? raw) => switch (raw) {
    'SCHEDULED' => scheduled,
    'IN_PROGRESS' => inProgress,
    'HALFTIME' => halftime,
    'FINAL' => finalScore,
    'POSTPONED' => postponed,
    'CANCELLED' => cancelled,
    'DELAYED' => delayed,
    'POSTED' => posted,
    _ => unknown,
  };
}

class SportTeam {
  const SportTeam({
    required this.id,
    required this.espnId,
    required this.name,
    required this.displayName,
    required this.abbreviation,
    this.logoUrl,
    this.color,
    this.alternateColor,
  });

  factory SportTeam.fromJson(Json json) => SportTeam(
    id: _nonEmpty(json['id']),
    espnId: json['espnId']?.toString() ?? '',
    name: json['name'] as String? ?? '',
    displayName: json['displayName'] as String? ?? json['name'] as String? ?? '',
    abbreviation: json['abbreviation'] as String? ?? '',
    logoUrl: _nonEmpty(json['logoUrl']),
    color: _nonEmpty(json['color']),
    alternateColor: _nonEmpty(json['alternateColor']),
  );

  /// OUR id, not ESPN's; null for a team the API has never ingested. Entering
  /// a match room on a side needs a local team row, so a null id makes the
  /// crest untappable. An ordinary state from the live ESPN proxy, not an error.
  final String? id;
  final String espnId;
  final String name;
  final String displayName;
  final String abbreviation;
  final String? logoUrl;

  /// Hex without a leading `#`, straight from ESPN.
  final String? color;
  final String? alternateColor;
}

class SportLeague {
  const SportLeague({
    required this.id,
    required this.name,
    required this.abbreviation,
    this.logoUrl,
  });

  factory SportLeague.fromJson(Json json) => SportLeague(
    id: json['id']?.toString() ?? '',
    name: json['name'] as String? ?? '',
    abbreviation: json['abbreviation'] as String? ?? '',
    logoUrl: _nonEmpty(json['logoUrl']),
  );

  final String id;
  final String name;
  final String abbreviation;
  final String? logoUrl;

  /// What a chip or a card header shows.
  String get shortName => abbreviation.isNotEmpty ? abbreviation : name;
}

class SportFixture {
  const SportFixture({
    required this.id,
    required this.gameDate,
    required this.status,
    required this.homeScore,
    required this.awayScore,
    required this.homeTeam,
    required this.awayTeam,
    this.league,
    this.statusDetail,
    this.clock,
    this.venue,
    this.broadcast,
    this.roomParticipantCount,
    this.espnId,
  });

  factory SportFixture.fromJson(Json json) => SportFixture(
    id: json['id']?.toString() ?? '',
    espnId:
        _nonEmpty(json['espnId']?.toString()) ??
        (json['id'] is String && (json['id'] as String).startsWith('espn:')
            ? (json['id'] as String).substring(5)
            : null),
    gameDate: DateTime.tryParse(json['gameDate']?.toString() ?? '')?.toLocal() ?? DateTime(0),
    status: SportEventStatus.parse(json['status']),
    statusDetail: _nonEmpty(json['statusDetail']),
    clock: _nonEmpty(json['clock']),
    homeScore: _int(json['homeScore']),
    awayScore: _int(json['awayScore']),
    venue: _nonEmpty(json['venue']),
    broadcast: _nonEmpty(json['broadcast']),
    league: json['league'] is Map ? SportLeague.fromJson(unwrapObject(json['league'])) : null,
    homeTeam: SportTeam.fromJson(unwrapObject(json['homeTeam'])),
    awayTeam: SportTeam.fromJson(unwrapObject(json['awayTeam'])),
    roomParticipantCount: json['roomParticipantCount'] is num
        ? (json['roomParticipantCount'] as num).toInt()
        : null,
  );

  final String id;

  /// Stable provider identity, including while the local match room is syncing.
  final String? espnId;

  /// Local time.
  final DateTime gameDate;
  final SportEventStatus status;

  /// ESPN's own wording ("Postponed", "FT (pens)").
  final String? statusDetail;
  final String? clock;
  final int homeScore;
  final int awayScore;
  final String? venue;
  final String? broadcast;
  final SportLeague? league;
  final SportTeam homeTeam;
  final SportTeam awayTeam;

  /// People connected to this fixture's match room. Null means "not tracked"
  /// (older API builds), never zero: the pill hides the count instead.
  final int? roomParticipantCount;

  bool get isLive => status == SportEventStatus.inProgress || status == SportEventStatus.halftime;
  bool get isFinished => status == SportEventStatus.finalScore;

  /// Scores are meaningless before kickoff: a 0-0 on an unplayed fixture misleads.
  bool get hasScore => status != SportEventStatus.scheduled && status != SportEventStatus.postponed;

  /// A fixture straight from the ESPN proxy, not synced yet: no room to enter.
  bool get isSynced => !id.startsWith('espn:');
}

int _int(Object? value) => value is num ? value.toInt() : 0;

String? _nonEmpty(Object? value) => value is String && value.isNotEmpty ? value : null;
