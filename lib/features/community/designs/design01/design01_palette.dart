import 'package:flutter/widgets.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/tokens.dart';
import '../../data/room_category.dart';
import '../../globe/community_geo.dart';
import '../../globe/country_centroids.dart';

/// Design 01's own colours: the main theme's maroon night with a deep rose
/// accent and muted jewel tones, kept apart from the main design's tokens so
/// the two can drift independently.
abstract final class D1Colors {
  static const ground = ChummePalette.maroon950;
  static const surface = ChummePalette.maroon800;
  static const raised = ChummePalette.maroon700;
  static const handle = ChummePalette.fog900;
  static const text = ChummePalette.white;
  static const textMuted = ChummePalette.fog500;
  static const onAccent = ChummePalette.white;
  static const onText = ChummePalette.maroon900;
  static const accent = ChummePalette.circlesRose;
  static const live = ChummePalette.circlesLive;

  static const ocean = ChummePalette.circlesOcean;
  static const land = ChummePalette.mauve800;

  /// The main globe's atmosphere, so both globes sit in the same night.
  static const fog = ChummePalette.globeFog;
  static const horizon = ChummePalette.globeHorizon;
  static const space = ChummePalette.globeSpace;

  /// Quiet → Buzzing, for the legend.
  static const heat = [
    ChummePalette.circlesHeatQuiet,
    ChummePalette.circlesHeatWarm,
    ChummePalette.circlesHeatHot,
  ];

  /// Tag colours, in chip order.
  static const tags = [
    ChummePalette.circlesRose, // rose
    ChummePalette.circlesPlum, // plum
    ChummePalette.circlesTeal, // teal
    ChummePalette.circlesAmber, // amber
    ChummePalette.circlesSteel, // steel
    ChummePalette.circlesSage, // sage
  ];
}

/// A Circle's category for the chips: its first tag.
String? circleTag(RoomCategory c) {
  final tag = c.tags.firstOrNull?.trim();
  return tag == null || tag.isEmpty ? null : tag;
}

/// The busiest tags, most Circles first, for the chip row.
List<String> topTags(List<RoomCategory> circles, {int max = 8}) {
  final counts = <String, int>{};
  for (final c in circles) {
    if (circleTag(c) case final tag?) counts[tag] = (counts[tag] ?? 0) + 1;
  }
  final tags = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  return tags.take(max).toList();
}

Color tagColor(List<String> tags, String? tag) {
  final i = tag == null ? -1 : tags.indexOf(tag);
  return D1Colors.tags[(i < 0 ? tags.length : i) % D1Colors.tags.length];
}

/// A stand-in icon for a Circle without an emoji, from words in its tag/name.
IconData circleIcon(RoomCategory c) {
  final words = '${circleTag(c) ?? ''} ${c.name}'.toLowerCase();
  bool has(List<String> keys) => keys.any(words.contains);
  if (has(['film', 'movie', 'cinema', 'bollywood'])) return PhosphorIconsFill.filmSlate;
  if (has(['k-pop', 'kpop', 'idol'])) return PhosphorIconsFill.microphoneStage;
  if (has(['music', 'beat', 'song', 'band'])) return PhosphorIconsFill.musicNote;
  if (has(['sport', 'ball', 'football', 'soccer'])) return PhosphorIconsFill.soccerBall;
  if (has(['game', 'esport'])) return PhosphorIconsFill.gameController;
  if (has(['anime', 'art', 'draw'])) return PhosphorIconsFill.palette;
  if (has(['food', 'cook'])) return PhosphorIconsFill.forkKnife;
  if (has(['book', 'read'])) return PhosphorIconsFill.bookOpen;
  return PhosphorIconsFill.usersThree;
}

/// 738 → "738 members", 1000 → "1k members", 12400 → "12.4k members".
String compactMembers(int n) {
  String trim(double v) => v.toStringAsFixed(v < 10 ? 1 : 0).replaceAll(RegExp(r'\.0$'), '');
  final count = n >= 1000000
      ? '${trim(n / 1000000)}M'
      : n >= 1000
      ? '${trim(n / 1000)}k'
      : '$n';
  return '$count ${n == 1 ? 'member' : 'members'}';
}

/// Where a Circle is, for its card: its first known country, else the
/// supported country nearest to where it sits on the globe. Worked out once
/// per placed Circle (a refetch places them afresh), not on every rebuild.
String placeLabel(CommunityPoint p) => _places[p] ??= _place(p);

final _places = Expando<String>('placeLabel');

String _place(CommunityPoint p) {
  String? name(String code) => supportedCountries.where((c) => c.code == code).firstOrNull?.name;
  for (final country in p.category.targetCountries) {
    final trimmed = country.trim();
    final byCode = trimmed.length == 2 ? name(trimmed.toUpperCase()) : null;
    if (byCode != null) return byCode;
    if (countryCentroid(trimmed) != null) return trimmed;
  }
  return name(nearestSupportedCountry(p.lng, p.lat)) ?? '';
}
