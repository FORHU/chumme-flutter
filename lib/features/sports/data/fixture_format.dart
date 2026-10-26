import 'dart:math' as math;
import 'dart:ui' show Color;

import '../../../ds/color_utils.dart';
import 'sport_models.dart';

/// How fixtures read on screen. Port of the presentation helpers in RN
/// `services/api/sports.service.ts`.

/// `1234` → `1.2k`. Below 1,000 the exact number is more useful.
String formatListenerCount(int count) {
  if (count < 1000) return '$count';
  return '${(count / 1000).toStringAsFixed(count < 10000 ? 1 : 0)}k';
}

String _hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// The short badge on a fixture: the clock while live, HT, FT, kickoff time;
/// ESPN's own wording for anything else ("Postponed", "FT (pens)").
String statusLabel(SportFixture fixture) => switch (fixture.status) {
  SportEventStatus.inProgress =>
    fixture.clock?.trim().isNotEmpty == true ? fixture.clock!.trim() : 'LIVE',
  SportEventStatus.halftime => 'HT',
  SportEventStatus.finalScore => 'FT',
  SportEventStatus.scheduled => _hhmm(fixture.gameDate),
  _ => fixture.statusDetail ?? fixture.status.name.toUpperCase(),
};

/// The darkest a club colour may be anywhere in sports: a navy or maroon
/// primary disappears on the near-black ground (Bologna #1a2f48, Juventus
/// #000000). 0.2 relative luminance is 4.5:1 against the background.
const double _minTeamLuminance = 0.2;

/// The team's colour, lifted to read on dark; [fallback] when ESPN sent none.
Color teamColor(SportTeam team, Color fallback) => _clubColor(team.color) ?? fallback;

Color? _clubColor(String? hex) {
  final raw = hex?.replaceFirst('#', '').trim();
  if (raw == null || !RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(raw)) return null;
  return readableOnDark(parseHexColor(raw)!, minLuminance: _minTeamLuminance);
}

/// Straight-line distance in RGB (0-255 per channel): 0 identical, ~441 max.
double _distance(Color a, Color b) {
  int ch(double v) => (v * 255).round();
  return math.sqrt(
    math.pow(ch(a.r) - ch(b.r), 2) +
        math.pow(ch(a.g) - ch(b.g), 2) +
        math.pow(ch(a.b) - ch(b.b), 2),
  );
}

/// Below this two club colours read as one on a dark ground. Calibrated on
/// real fixtures: Barcelona vs Feyenoord measures 104 and is indistinguishable;
/// comfortably different pairs sit above 200.
const double _minSideDistance = 130;

/// The two colours a match room paints its sides with. Club primaries collide
/// often (red and yellow dominate football), so the away side falls back to
/// its alternate colour, then the home side to its; only if both fail does it
/// use [fallback], because two sides that look alike defeat the layout.
({Color home, Color away}) resolveSideColors(
  SportTeam home,
  SportTeam away, {
  required ({Color home, Color away}) fallback,
}) {
  final homeColor = teamColor(home, fallback.home);
  final awayColor = teamColor(away, fallback.away);
  bool apart(Color a, Color b) => _distance(a, b) >= _minSideDistance;

  if (apart(homeColor, awayColor)) return (home: homeColor, away: awayColor);
  final awayAlt = _clubColor(away.alternateColor);
  if (awayAlt != null && apart(homeColor, awayAlt)) return (home: homeColor, away: awayAlt);
  final homeAlt = _clubColor(home.alternateColor);
  if (homeAlt != null && apart(homeAlt, awayColor)) return (home: homeAlt, away: awayColor);
  return fallback;
}

/// Does this fixture match the search box? Either team by full name, short
/// name or abbreviation ("MUN", "BVB" are how fans name clubs), the league,
/// or the venue. Filters the loaded week on the device: instant, no request
/// per keystroke.
bool matchesQuery(SportFixture fixture, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return [
    fixture.homeTeam.displayName,
    fixture.homeTeam.name,
    fixture.homeTeam.abbreviation,
    fixture.awayTeam.displayName,
    fixture.awayTeam.name,
    fixture.awayTeam.abbreviation,
    fixture.league?.name,
    fixture.league?.abbreviation,
    fixture.venue,
  ].any((field) => field != null && field.toLowerCase().contains(q));
}

/// A titled run of fixtures in the list.
typedef FixtureSection = ({String title, bool isLive, List<SportFixture> fixtures});

/// "Live Now" first (when anything is live), then the rest by local day, in
/// the order the API sent them.
List<FixtureSection> fixtureSections(List<SportFixture> fixtures, {DateTime? now}) {
  final live = fixtures.where((f) => f.isLive).toList();
  final days = <DateTime, List<SportFixture>>{};
  for (final f in fixtures.where((f) => !f.isLive)) {
    final d = f.gameDate;
    (days[DateTime(d.year, d.month, d.day)] ??= []).add(f);
  }
  return [
    if (live.isNotEmpty) (title: 'Live Now', isLive: true, fixtures: live),
    for (final MapEntry(:key, :value) in days.entries)
      (title: dayLabel(key, now: now), isLive: false, fixtures: value),
  ];
}

/// The Sports tab's day tabs.
enum FixtureDay {
  yesterday('Yesterday'),
  today('Today'),
  upcoming('Upcoming');

  const FixtureDay(this.label);
  final String label;
}

/// The fixtures [day] lists: yesterday's and today's by local date (a match
/// still live from yesterday counts as today), upcoming from tomorrow on.
List<SportFixture> fixturesOn(FixtureDay day, List<SportFixture> fixtures, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final tomorrow = DateTime(n.year, n.month, n.day + 1);
  return fixtures.where((f) {
    final d = f.gameDate;
    return switch (day) {
      FixtureDay.yesterday => d.isBefore(today) && !f.isLive,
      FixtureDay.today => f.isLive || (!d.isBefore(today) && d.isBefore(tomorrow)),
      FixtureDay.upcoming => !d.isBefore(tomorrow) && !f.isLive,
    };
  }).toList();
}

/// Sections for one day tab. Today is "Live Now", "Later Today", then
/// "Final"; yesterday is one run; upcoming goes by day.
List<FixtureSection> daySections(FixtureDay day, List<SportFixture> fixtures, {DateTime? now}) {
  final list = fixturesOn(day, fixtures, now: now);
  if (list.isEmpty) return const [];
  switch (day) {
    case FixtureDay.yesterday:
      return [(title: 'Results', isLive: false, fixtures: list)];
    case FixtureDay.upcoming:
      return fixtureSections(list, now: now);
    case FixtureDay.today:
      final live = list.where((f) => f.isLive).toList();
      final done = list.where((f) => f.isFinished).toList();
      final later = list.where((f) => !f.isLive && !f.isFinished).toList();
      return [
        if (live.isNotEmpty) (title: 'Live Now', isLive: true, fixtures: live),
        if (later.isNotEmpty) (title: 'Later Today', isLive: false, fixtures: later),
        if (done.isNotEmpty) (title: 'Final', isLive: false, fixtures: done),
      ];
  }
}

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Today", "Tomorrow", else "Monday, Oct 20" (RN `toLocaleDateString` in en).
String dayLabel(DateTime day, {DateTime? now}) {
  final today = now ?? DateTime.now();
  bool same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
  if (same(day, today)) return 'Today';
  if (same(day, DateTime(today.year, today.month, today.day + 1))) return 'Tomorrow';
  return '${_weekdays[day.weekday - 1]}, ${_months[day.month - 1]} ${day.day}';
}
