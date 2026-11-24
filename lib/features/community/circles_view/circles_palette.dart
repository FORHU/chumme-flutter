import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/tokens.dart';
import '../data/room_category.dart';
import '../globe/community_geo.dart';
import '../globe/country_centroids.dart';

/// The Circles tab's colours: the main theme's maroon night with a deep rose
/// accent and muted jewel tones, kept apart from the main design's tokens so
/// the two can drift independently. The search pill and region cards are in
/// here too.
///
/// Mode-dependent colours are instance fields, read with [CirclesColors.of]; the
/// jewel tones that read the same on either ground ([tags], [ranks])
/// are static.
@immutable
class CirclesColors {
  const CirclesColors({
    required this.ground,
    required this.surface,
    required this.raised,
    required this.text,
    required this.textMuted,
    required this.onAccent,
    required this.onText,
    required this.accent,
    required this.live,
    required this.edge,
    required this.chipEdge,
    required this.cardShadow,
    required this.titleShadows,
    required this.ocean,
    required this.heat,
    required this.graticule,
    required this.fog,
    required this.horizon,
    required this.space,
    required this.field,
    required this.fieldBorder,
    required this.hint,
    required this.card,
    required this.cardBorder,
    required this.isLight,
  });

  /// The main globe's night: both globes sit in it.
  static final dark = CirclesColors(
    ground: ChummePalette.maroon950,
    surface: ChummePalette.maroon800,
    raised: ChummePalette.maroon700,
    text: ChummePalette.white,
    textMuted: ChummePalette.fog500,
    onAccent: ChummePalette.white,
    onText: ChummePalette.maroon900,
    accent: ChummePalette.circlesRose,
    live: ChummePalette.circlesLive,
    edge: ChummePalette.white.withValues(alpha: 0.06),
    chipEdge: ChummePalette.transparent,
    cardShadow: ChummePalette.shadow40,
    titleShadows: const [Shadow(color: ChummePalette.shadow80, blurRadius: 8)],
    ocean: ChummePalette.circlesOcean,
    heat: ChummePalette.circlesHeatNight,
    graticule: ChummePalette.white.withValues(alpha: 0.07),
    fog: ChummePalette.globeFog,
    horizon: ChummePalette.globeHorizon,
    space: ChummePalette.globeSpace,
    field: ChummePalette.circlesField,
    fieldBorder: ChummePalette.circlesFieldBorder,
    hint: ChummePalette.circlesHint,
    card: ChummePalette.circlesCard,
    cardBorder: ChummePalette.circlesCardBorder,
    isLight: false,
  );

  /// Cream land in lavender water on a paper page, with white cards that need
  /// a hairline and a soft shadow to stand off it. Text is the main theme's
  /// ink; live green and the rank/tag tones go darker where they're text.
  static final light = CirclesColors(
    ground: ChummePalette.paper50,
    surface: ChummePalette.white,
    raised: ChummePalette.white,
    text: ChummePalette.maroon700,
    textMuted: ChummePalette.fog700,
    onAccent: ChummePalette.white,
    onText: ChummePalette.white,
    accent: ChummePalette.circlesRose,
    live: ChummePalette.mint700,
    edge: ChummePalette.maroon900.withValues(alpha: 0.1),
    chipEdge: ChummePalette.maroon900.withValues(alpha: 0.16),
    cardShadow: ChummePalette.maroon900.withValues(alpha: 0.18),
    titleShadows: const [],
    ocean: ChummePalette.lavender200,
    heat: ChummePalette.circlesHeatDay,
    graticule: ChummePalette.maroon900.withValues(alpha: 0.08),
    fog: ChummePalette.paper100,
    horizon: ChummePalette.lavender100,
    space: ChummePalette.paper50,
    field: ChummePalette.white,
    fieldBorder: ChummePalette.maroon900.withValues(alpha: 0.16),
    hint: ChummePalette.fog700,
    card: ChummePalette.white,
    cardBorder: ChummePalette.maroon900.withValues(alpha: 0.1),
    isLight: true,
  );

  static CirclesColors of(BuildContext context) =>
      Theme.brightnessOf(context) == Brightness.light ? light : dark;

  final Color ground;
  final Color surface;

  /// Cards, chips and buttons over the globe.
  final Color raised;
  final Color text;
  final Color textMuted;
  final Color onAccent;

  /// The label on a selected chip, whose fill is [text].
  final Color onText;
  final Color accent;
  final Color live;

  /// A card's outline, and the outline of an idle chip.
  final Color edge;
  final Color chipEdge;
  final Color cardShadow;

  /// What keeps a heading legible over the globe.
  final List<Shadow> titleShadows;

  /// The loading stand-in's globe; the real one is Mapbox Standard's.
  final Color ocean;

  /// The heat's colours from few Circles to many, for [heatStops].
  final List<Color> heat;
  final Color graticule;
  final Color fog;
  final Color horizon;
  final Color space;

  // The search pill and the region cards.
  final Color field;
  final Color fieldBorder;
  final Color hint;
  final Color card;
  final Color cardBorder;

  final bool isLight;

  /// The heatmap densities [heat]'s colours sit at; density 0 is transparent.
  /// Starts low, so the faint haze reaches well out from each patch.
  static const heatStops = [0.03, 0.15, 0.35, 0.58, 0.80, 1.0];

  /// [c] as text or a thin glyph: on a light ground the jewel tones (ochre,
  /// copper, live green) fall under 3:1, so they're deepened toward the ink.
  Color ink(Color c) => isLight ? Color.lerp(c, text, 0.4)! : c;

  /// Tag colours, in chip order.
  static const tags = [
    ChummePalette.circlesRose, // rose
    ChummePalette.circlesPlum, // plum
    ChummePalette.circlesTeal, // teal
    ChummePalette.circlesAmber, // amber
    ChummePalette.circlesSteel, // steel
    ChummePalette.circlesSage, // sage
  ];

  /// Region badges by rank.
  static const ranks = [
    ChummePalette.circlesBrick, // brick
    ChummePalette.circlesCopper, // copper
    ChummePalette.circlesOchre, // ochre
    ChummePalette.circlesTeal, // teal
    ChummePalette.circlesSteel, // steel
    ChummePalette.circlesPlum, // plum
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
  return CirclesColors.tags[(i < 0 ? tags.length : i) % CirclesColors.tags.length];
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
