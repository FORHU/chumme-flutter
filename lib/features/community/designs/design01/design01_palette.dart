import 'package:flutter/widgets.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../data/room_category.dart';
import '../../globe/community_geo.dart';
import '../../globe/country_centroids.dart';

/// Design 01's own colours: a soft plum night with pastel accents, kept apart
/// from the main design's tokens so the two can drift independently.
abstract final class D1Colors {
  static const ground = Color(0xFF151017);
  static const surface = Color(0xFF1E1922);
  static const raised = Color(0xFF2A2430);
  static const handle = Color(0xFF4A4250);
  static const text = Color(0xFFFFFFFF);
  static const textMuted = Color(0xFFA79CA9);
  static const onAccent = Color(0xFF1A1420);
  static const accent = Color(0xFFF7A6C9);
  static const live = Color(0xFF6EE7B7);

  static const ocean = Color(0xFF2B2333);
  static const land = Color(0xFF4A3F55);
  static const rim = Color(0xFFFF8CBE);

  /// Quiet → Buzzing, for the legend.
  static const heat = [Color(0xFFB98AF0), Color(0xFFF49AC1), Color(0xFFF7B0A0)];

  /// Tag colours, in chip order.
  static const tags = [
    Color(0xFFF7A6C9), // pink
    Color(0xFFC4A7F2), // lavender
    Color(0xFF6EE7B7), // mint
    Color(0xFFFDBA8C), // peach
    Color(0xFF8CD3F7), // sky
    Color(0xFFFDE68A), // butter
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
