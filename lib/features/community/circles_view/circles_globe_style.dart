import 'dart:convert';
import 'dart:io' show zlib;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color;

import '../globe/community_geo.dart';
import 'circles_palette.dart';

/// Source, layer and image ids of the Circles globe.
abstract final class CirclesGlobeIds {
  static const circles = 'd1-circles';
  static const selected = 'd1-selected';
  static const heatLayer = 'd1-heat';
  static const dotLayer = 'd1-dot';
  static const selectedDotLayer = 'd1-selected-dot';
  static const selectedLayer = 'd1-selected-ring';

  /// The imported Mapbox Standard basemap.
  static const basemap = 'basemap';

  /// The dot's icon, added once the style is in ([circlesDotImage]).
  static const dotImage = 'd1-dot-image';
}

/// Mapbox Standard's config: the faded theme, lit as night in dark mode and
/// day in light mode. Also set on the import once the style is in: on the
/// first load the map can keep the stock Standard it opened with, lit by day.
Map<String, Object> circlesBasemapConfig(CirclesColors palette) => {
  'theme': 'faded',
  'lightPreset': palette.isLight ? 'day' : 'night',
};

/// Mapbox Standard ([circlesBasemapConfig]) under a faint graticule, the heat
/// and the Circle dots. As on Snap Map the two are separate: the heat glows at
/// every Circle's centre, busier ones hotter, while the dots declutter. On a
/// zoomed-out globe only the biggest Circles show at all, as heat and dots
/// ([_byTier]); zooming in brings in smaller and smaller ones, and the dots
/// that would overlap a busier one stay out until there's room. The fog is ours, not Standard's, so the space round the
/// globe stays the page's colour.
///
/// [palette] picks the night or the light-mode look: the style is rebuilt and
/// reloaded when the app's mode changes.
String circlesGlobeStyleJson({required CirclesColors palette}) => jsonEncode({
  'version': 8,
  'name': 'Chumme Circles',
  'imports': [
    {
      'id': CirclesGlobeIds.basemap,
      'url': 'mapbox://styles/mapbox/standard',
      'config': circlesBasemapConfig(palette),
    },
  ],
  'projection': {'name': 'globe'},
  // Overrides Standard's fog, whose space is navy even by day.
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
    'graticule': {'type': 'geojson', 'data': _graticule()},
    CirclesGlobeIds.circles: {'type': 'geojson', 'data': _empty},
    CirclesGlobeIds.selected: {'type': 'geojson', 'data': _empty},
  },
  // Layers without a slot draw over all of Standard, labels included. Every
  // visible one is fully emissive: Standard's night light would dim it.
  'layers': [
    {
      'id': 'd1-graticule',
      'type': 'line',
      // Under Standard's labels.
      'slot': 'middle',
      'source': 'graticule',
      'paint': {
        'line-color': _rgba(palette.graticule, palette.graticule.a),
        'line-width': 0.8,
        'line-emissive-strength': 1,
      },
    },
    {
      'id': CirclesGlobeIds.heatLayer,
      'type': 'heatmap',
      // Under Standard's labels, so place names stay readable through it.
      'slot': 'middle',
      'source': CirclesGlobeIds.circles,
      'paint': {
        // Busier Circles burn hotter; sqrt keeps one huge Circle from
        // swamping its neighbours. Zoomed out only the big ones glow at all
        // ([_byTier]); a small one's heat comes in as the globe comes closer.
        'heatmap-weight': _byTier(_localWeight),
        // Wide kernels, so the glows overlap and pool: the more Circles in a
        // place, the broader and hotter its patch. A busier Circle's kernel is
        // wider too. They grow with zoom to keep the spread on screen.
        'heatmap-radius': [
          'interpolate', ['linear'], ['zoom'], //
          for (final (zoom, px) in const [(0, 18), (3, 26), (6, 38), (9, 52), (11, 62)]) ...[
            zoom,
            ['*', px, _heatSpread],
          ],
        ],
        // Low on the whole globe: there the kernels stack many Circles deep
        // and would burn most patches to the hottest colour. Rising as zooming
        // in spreads them apart.
        'heatmap-intensity': _byZoom([0, 0.3, 2, 0.45, 5, 1.0, 9, 1.8]),
        'heatmap-color': [
          'interpolate', ['linear'], ['heatmap-density'], //
          // Density 0 must be clear, or the whole globe takes the first colour.
          0, 'rgba(0, 0, 0, 0)',
          for (final (i, stop) in CirclesColors.heatStops.indexed) ...[
            stop,
            _rgba(palette.heat[i], palette.heat[i].a),
          ],
        ],
        // Softer on the whole globe, so the land reads through the glow.
        'heatmap-opacity': _byZoom([0, 0.7, 3, 0.8, 6, 0.9]),
      },
    },
    // A symbol, not a circle, for Mapbox's collision: a dot that would overlap
    // a busier one is left out until zooming in makes room for it. On top, so
    // it's placed first and Standard's labels give way to it, not it to them.
    {
      'id': CirclesGlobeIds.dotLayer,
      'type': 'symbol',
      'source': CirclesGlobeIds.circles,
      'layout': {
        'icon-image': CirclesGlobeIds.dotImage,
        // A small Circle's dot isn't drawn (or tappable) until zoomed in far
        // enough for its size ([_byTier]). Sized 0 rather than filtered out:
        // a filter's zoom is only checked at whole zoom levels.
        'icon-size': _byTier(const [
          'interpolate',
          ['linear'],
          _localWeight,
          0,
          0.7,
          1,
          1.4,
        ]),
        // The busiest Circle wins a collision.
        'symbol-sort-key': ['-', _sqrtMembers],
        // Room round each dot: wide on the whole globe, so only the busiest
        // show, narrowing as the globe comes closer.
        'icon-padding': _byZoom([0, 14, 4, 8, 8, 2]),
        'icon-allow-overlap': false,
        'icon-ignore-placement': false,
      },
      'paint': {
        'icon-color': ['get', 'color'],
        'icon-opacity': const [
          'interpolate',
          ['linear'],
          _localWeight,
          0,
          0.35,
          1,
          1,
        ],
        'icon-emissive-strength': 1,
      },
    },
    // The picked Circle is always drawn, even where its dot lost a collision.
    {
      'id': CirclesGlobeIds.selectedDotLayer,
      'type': 'circle',
      'source': CirclesGlobeIds.selected,
      'paint': {
        'circle-radius': _dotRadius,
        'circle-color': ['get', 'color'],
        'circle-emissive-strength': 1,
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
        'circle-emissive-strength': 1,
      },
    },
  ],
});

/// The Circles, coloured by [colorOf], with their `members` for the heat and
/// the dots' order, and the size `tier` that decides from which zoom they
/// show at all.
String circlesPointsGeoJson(
  Iterable<CommunityPoint> points,
  Color Function(CommunityPoint) colorOf, {
  Iterable<CommunityPoint>? rankingPoints,
}) {
  // Rank against the visible area after zooming in. Keep every point in the
  // source so moving the camera never removes communities from the map.
  final ranked = (rankingPoints ?? points).toList();
  final tiers = _tiersByCount(ranked);
  final maximum = ranked.fold<int>(0, (n, p) => math.max(n, p.category.membersCount));
  return _collection([
    for (final p in points)
      _point(p, {
        ..._props(p, colorOf),
        'tier': tiers[p.category.membersCount] ?? _smallestTier,
        // Sqrt softens outliers while keeping the local leader at full glow.
        // All-zero areas share the minimum emphasis rather than dividing by 0.
        'localWeight': maximum <= 0
            ? 0.0
            : math.sqrt((p.category.membersCount / maximum).clamp(0.0, 1.0)),
      }),
  ]);
}

String circlesSelectedGeoJson(CommunityPoint? p, Color Function(CommunityPoint) colorOf) =>
    _collection([if (p != null) _point(p, _props(p, colorOf))]);

Map<String, Object> _props(CommunityPoint p, Color Function(CommunityPoint) colorOf) => {
  'id': p.id,
  'color': cssHex(colorOf(p)),
  'members': p.category.membersCount,
};

/// Zoomed out, only the biggest Circles show, as heat and as dots; smaller
/// ones come in as the globe is zoomed in. Each point carries a `tier` (0 =
/// biggest, see [_tiersByCount]), and these stops say which tiers are in by
/// each zoom. Between two stops a tier fades in rather than popping. The globe
/// opens at about zoom 1.6.
const List<(double zoom, int tier)> _revealStops = [
  (2.1, 0),
  (2.4, 1),
  (2.9, 1),
  (3.2, 2),
  (3.7, 2),
  (4.0, 3),
];

/// [value] for the tiers in at the zoom, and 0 for the rest.
List<Object> _byTier(Object value) => [
  'interpolate',
  ['linear'],
  ['zoom'],
  for (final (zoom, tier) in _revealStops) ...[
    zoom,
    tier >= _smallestTier
        ? value
        : [
            'case',
            [
              '<=',
              ['get', 'tier'],
              tier,
            ],
            value,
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
/// share a tier.
Map<int, int> _tiersByCount(Iterable<CommunityPoint> points) {
  final counts = [for (final p in points) p.category.membersCount]..sort((a, b) => b - a);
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

/// A dot's radius, in points.
const double _dotRadius = 9;

/// The dot icon's pixels per point.
const double circlesDotImageScale = 3;

/// The dot as a signed-distance-field icon, so `icon-color` tints it: alpha
/// 0.75 on the dot's edge, rising inside and falling to 0 across a buffer
/// outside. A PNG, [size] pixels square at [circlesDotImageScale]: the plugin
/// decodes `MbxImage.data` as an image file on both platforms (Android's
/// BitmapFactory, iOS's UIImage), so raw pixels fail to load.
({Uint8List data, int size}) circlesDotImage() {
  const scale = circlesDotImageScale;
  const radius = _dotRadius * scale;
  const buffer = 3 * scale;
  final size = ((radius + buffer) * 2).ceil();
  final centre = size / 2;
  // White, with the distance field in the alpha.
  final rgba = Uint8List(size * size * 4)..fillRange(0, size * size * 4, 255);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final d = math.sqrt(math.pow(x + 0.5 - centre, 2) + math.pow(y + 0.5 - centre, 2));
      rgba[(y * size + x) * 4 + 3] = ((0.75 + (radius - d) * 0.75 / buffer).clamp(0.0, 1.0) * 255)
          .round();
    }
  }
  return (data: _png(rgba, size, size), size: size);
}

/// [rgba] (straight alpha, row by row) as a PNG file.
Uint8List _png(Uint8List rgba, int width, int height) {
  // Each row starts with its filter type: 0, none.
  final raw = BytesBuilder(copy: false);
  for (var y = 0; y < height; y++) {
    raw
      ..addByte(0)
      ..add(Uint8List.sublistView(rgba, y * width * 4, (y + 1) * width * 4));
  }
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bits per channel
    ..setUint8(9, 6); // RGBA
  return (BytesBuilder(copy: false)
        ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        ..add(_pngChunk('IHDR', header.buffer.asUint8List()))
        ..add(_pngChunk('IDAT', zlib.encode(raw.takeBytes())))
        ..add(_pngChunk('IEND', const [])))
      .takeBytes();
}

Uint8List _pngChunk(String type, List<int> data) {
  final body = [...ascii.encode(type), ...data];
  final length = ByteData(4)..setUint32(0, data.length);
  final crc = ByteData(4)..setUint32(0, _crc32(body));
  return Uint8List.fromList([...length.buffer.asUint8List(), ...body, ...crc.buffer.asUint8List()]);
}

int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c ^= b;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
  }
  return c ^ 0xFFFFFFFF;
}

const _sqrtMembers = [
  'sqrt',
  ['get', 'members'],
];

const _localWeight = ['get', 'localWeight'];

/// Local leaders have broader glows, including small neighborhood Circles.
const _heatSpread = [
  'interpolate', ['linear'], _localWeight, //
  0, 0.8, 0.5, 1.0, 1, 1.4,
];

/// A linear zoom ramp over [stops], zoom and value in turn.
List<Object> _byZoom(List<num> stops) => [
  'interpolate',
  ['linear'],
  ['zoom'],
  ...stops,
];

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
