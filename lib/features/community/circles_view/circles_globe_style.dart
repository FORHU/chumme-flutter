import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import '../globe/community_geo.dart';
import '../globe/globe_style.dart';
import 'circles_palette.dart';

/// Source and layer ids of the Circles globe.
abstract final class CirclesGlobeIds {
  static const circles = 'd1-circles';
  static const selected = 'd1-selected';
  static const hitLayer = 'd1-hit';
  static const dotLayer = 'd1-dot';
  static const selectedLayer = 'd1-selected-ring';
  static const selectedDotLayer = 'd1-selected-dot';
}

const double _dotRadius = 9;

/// Zoomed out, only the biggest Circles show; smaller ones appear as the globe
/// is zoomed in. Each point carries a `tier` (0 = biggest, see [_tierOf]), and
/// these stops say which tiers are drawn by each zoom. Between stops a dot
/// grows in from nothing rather than popping. The opening zoom is about 1.6.
const List<(double zoom, int tier)> _revealStops = [
  (2.0, 0),
  (2.3, 1),
  (2.6, 1),
  (2.9, 2),
  (3.2, 2),
  (3.5, 3),
];

/// A radius that is [size] for the tiers drawn at the zoom and 0 for the rest.
List<Object> _byTier(double size) => [
  'interpolate',
  ['linear'],
  ['zoom'],
  for (final (zoom, tier) in _revealStops) ...[
    zoom,
    tier >= _smallestTier
        ? size
        : [
            'case',
            [
              '<=',
              ['get', 'tier'],
              tier,
            ],
            size,
            0,
          ],
  ],
];

/// Share of Circles, by members, in each tier but the last: the top 15%, the
/// next 25%, the next 30%, and the rest.
const _tierCutoffs = [0.15, 0.40, 0.70];
const _smallestTier = 3;

/// Tiers by rank rather than by a fixed member count, so the globe never
/// opens empty however small the Circles are. Circles with the same count
/// share the tier of the first of them.
Map<int, int> _tiersByCount(Iterable<CommunityPoint> points) {
  final counts = [for (final p in points) p.category.membersCount]..sort((a, b) => b.compareTo(a));
  final tiers = <int, int>{};
  for (var i = 0; i < counts.length; i++) {
    tiers.putIfAbsent(counts[i], () => _tierOf(i / counts.length));
  }
  return tiers;
}

int _tierOf(double rank) {
  for (var t = 0; t < _tierCutoffs.length; t++) {
    if (rank < _tierCutoffs[t]) return t;
  }
  return _smallestTier;
}

/// A whole style, built here rather than fetched: two flat tones for land and
/// water, a faint graticule, the main globe's night atmosphere, and the Circle
/// layers (empty until [circlesPointsGeoJson] fills them). No roads, labels,
/// borders, heat wash or glow, and no glyphs or sprites to load.
///
/// [palette] picks the night or the light-mode look: the style is rebuilt and
/// reloaded when the app's mode changes.
String circlesGlobeStyleJson({required CirclesColors palette}) => jsonEncode({
  'version': 8,
  'name': 'Chumme Circles',
  'projection': {'name': 'globe'},
  'fog': {
    // Transparent: this tone is what blends over the globe's surface, and it
    // washed out the Circle dots toward the rim. The rim's glow is the
    // horizon colour below.
    'color': _rgba(palette.fog, 0),
    'high-color': _rgba(palette.horizon, 1),
    'space-color': _rgba(palette.space, 1),
    // Stars on a pale page would read as dust.
    'star-intensity': palette.isLight ? 0 : 0.1,
  },
  'sources': {
    'streets': {'type': 'vector', 'url': 'mapbox://mapbox.mapbox-streets-v8'},
    'graticule': {'type': 'geojson', 'data': _graticule()},
    CirclesGlobeIds.circles: {'type': 'geojson', 'data': _empty},
    CirclesGlobeIds.selected: {'type': 'geojson', 'data': _empty},
  },
  'layers': [
    // Land is the ground; water is drawn over it.
    {
      'id': 'd1-land',
      'type': 'background',
      'paint': {'background-color': _rgba(palette.land, 1)},
    },
    {
      'id': 'd1-water',
      'type': 'fill',
      'source': 'streets',
      'source-layer': 'water',
      'paint': {'fill-color': _rgba(palette.ocean, 1)},
    },
    {
      'id': 'd1-graticule',
      'type': 'line',
      'source': 'graticule',
      'paint': {'line-color': _rgba(palette.graticule, palette.graticule.a), 'line-width': 0.8},
    },
    // Nearly invisible, and wider than the dot: a finger lands on a 9px dot
    // only by luck. Mapbox skips a layer drawn at zero opacity when it's
    // queried, hence 0.01.
    {
      'id': CirclesGlobeIds.hitLayer,
      'type': 'circle',
      'source': CirclesGlobeIds.circles,
      'paint': {
        // Hidden dots can't be tapped either.
        'circle-radius': _byTier(GlobeConfig.dotTapRadius),
        // Transparent as well: at 1% a pale colour still showed as a halo.
        'circle-color': 'rgba(0, 0, 0, 0)',
        'circle-opacity': 0.01,
      },
    },
    {
      'id': CirclesGlobeIds.dotLayer,
      'type': 'circle',
      'source': CirclesGlobeIds.circles,
      'paint': {
        'circle-color': ['get', 'color'],
        'circle-radius': _byTier(_dotRadius),
        // Solid at every size: a translucent dot reads as blurry on the globe.
        'circle-opacity': 1,
      },
    },
    // The picked Circle shows whatever the zoom, even one too small to be
    // drawn there yet.
    {
      'id': CirclesGlobeIds.selectedDotLayer,
      'type': 'circle',
      'source': CirclesGlobeIds.selected,
      'paint': {
        'circle-color': ['get', 'color'],
        'circle-radius': _dotRadius,
      },
    },
    {
      'id': CirclesGlobeIds.selectedLayer,
      'type': 'circle',
      'source': CirclesGlobeIds.selected,
      'paint': {
        'circle-radius': 14,
        'circle-color': 'rgba(0, 0, 0, 0)',
        'circle-stroke-width': 2,
        'circle-stroke-color': _rgba(palette.text, 0.9),
      },
    },
  ],
});

/// The Circles, coloured by [colorOf], with `activity` 0–1 from their
/// members relative to the busiest, and the size `tier` that decides from
/// which zoom they show.
String circlesPointsGeoJson(
  Iterable<CommunityPoint> points,
  Color Function(CommunityPoint) colorOf,
) {
  final busiest = points.fold<int>(1, (m, p) => math.max(m, p.category.membersCount));
  final tiers = _tiersByCount(points);
  return _collection([
    for (final p in points)
      _point(p, {
        'id': p.id,
        'color': cssHex(colorOf(p)),
        'activity': math.sqrt(p.category.membersCount) / math.sqrt(busiest),
        'tier': tiers[p.category.membersCount] ?? _smallestTier,
      }),
  ]);
}

String circlesSelectedGeoJson(CommunityPoint? p, Color Function(CommunityPoint) colorOf) =>
    _collection([
      if (p != null) _point(p, {'color': cssHex(colorOf(p))}),
    ]);

const _empty = {'type': 'FeatureCollection', 'features': <Object>[]};

/// Parallels and meridians every 20°, with points every 5° so they follow the
/// globe's curve.
Map<String, Object> _graticule() {
  List<List<double>> line(Iterable<int> steps, List<double> Function(int) at) => [
    for (final s in steps) at(s),
  ];
  Iterable<int> range(int from, int to, int by) sync* {
    for (var v = from; v <= to; v += by) {
      yield v;
    }
  }

  return {
    'type': 'FeatureCollection',
    'features': [
      for (final lat in range(-80, 80, 20))
        _line(line(range(-180, 180, 5), (lng) => [lng.toDouble(), lat.toDouble()])),
      for (final lng in range(-180, 160, 20))
        _line(line(range(-85, 85, 5), (lat) => [lng.toDouble(), lat.toDouble()])),
    ],
  };
}

Map<String, Object> _line(List<List<double>> coordinates) => {
  'type': 'Feature',
  'geometry': {'type': 'LineString', 'coordinates': coordinates},
  'properties': const <String, Object>{},
};

Map<String, Object> _point(CommunityPoint p, Map<String, Object> properties) => {
  'type': 'Feature',
  'geometry': {
    'type': 'Point',
    'coordinates': [p.lng, p.lat],
  },
  'properties': properties,
};

String _collection(List<Object> features) =>
    jsonEncode({'type': 'FeatureCollection', 'features': features});

/// [alpha] is rounded: a colour's own alpha is a float32 (0.07 would print as
/// 0.07000000029802322).
String _rgba(Color c, double alpha) =>
    'rgba(${(c.r * 255).round()}, ${(c.g * 255).round()}, ${(c.b * 255).round()}, '
    '${double.parse(alpha.toStringAsFixed(3))})';
