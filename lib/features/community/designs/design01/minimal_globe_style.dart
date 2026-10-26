import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import '../../globe/community_geo.dart';
import '../../globe/globe_style.dart';
import 'design01_palette.dart';

/// How strongly the heat wash shows: Design 01 keeps it [subtle], Design 02
/// turns it up to [strong], Design 03 sits at [medium]. Pairs are (zoom 0, zoom 4); [alphas] are the
/// Quiet → Buzzing colours' opacities.
enum GlobeHeat {
  subtle(intensity: (0.6, 1.2), radius: (22, 40), alphas: (0.35, 0.55, 0.7), opacity: (0.45, 0.35)),
  medium(intensity: (0.9, 1.7), radius: (26, 46), alphas: (0.45, 0.7, 0.85), opacity: (0.65, 0.5)),
  strong(intensity: (1.2, 2.2), radius: (30, 52), alphas: (0.55, 0.8, 0.95), opacity: (0.85, 0.7));

  const GlobeHeat({
    required this.intensity,
    required this.radius,
    required this.alphas,
    required this.opacity,
  });

  final (double, double) intensity;
  final (double, double) radius;
  final (double, double, double) alphas;
  final (double, double) opacity;
}

/// Source and layer ids of Design 01's globe.
abstract final class MinimalGlobeIds {
  static const circles = 'd1-circles';
  static const selected = 'd1-selected';
  static const heatLayer = 'd1-heat';
  static const rippleLayer = 'd1-ripple';
  static const haloLayer = 'd1-halo';
  static const hitLayer = 'd1-hit';
  static const dotLayer = 'd1-dot';
  static const selectedLayer = 'd1-selected-ring';
}

/// Circles at least this busy (relative to the busiest) ripple.
const double rippleMinActivity = 0.55;

/// With `handover` the heat stands in for the dots when zoomed out, as on
/// the main globe (see [GlobeConfig]): heat alone up to zoom 7, dots fading in
/// by 7.5, heat gone by 8.
///
/// A whole style, built here rather than fetched: two flat tones for land and
/// water, a faint graticule, the pink rim of the atmosphere, and the Circle
/// layers (empty until [minimalPointsGeoJson] fills them). No roads, labels or
/// borders, and no glyphs or sprites to load.
String minimalGlobeStyleJson({GlobeHeat heat = GlobeHeat.subtle, bool handover = false}) =>
    jsonEncode({
      'version': 8,
      'name': 'Chumme Design 01',
      'projection': {'name': 'globe'},
      'fog': {
        'color': _rgba(D1Colors.ocean, 1),
        'high-color': _rgba(D1Colors.rim, 0.55),
        'horizon-blend': 0.08,
        'space-color': _rgba(D1Colors.ground, 1),
        'star-intensity': 0,
      },
      'sources': {
        'streets': {'type': 'vector', 'url': 'mapbox://mapbox.mapbox-streets-v8'},
        'graticule': {'type': 'geojson', 'data': _graticule()},
        MinimalGlobeIds.circles: {'type': 'geojson', 'data': _empty},
        MinimalGlobeIds.selected: {'type': 'geojson', 'data': _empty},
      },
      'layers': [
        // Land is the ground; water is drawn over it.
        {
          'id': 'd1-land',
          'type': 'background',
          'paint': {'background-color': _rgba(D1Colors.land, 1)},
        },
        {
          'id': 'd1-water',
          'type': 'fill',
          'source': 'streets',
          'source-layer': 'water',
          'paint': {'fill-color': _rgba(D1Colors.ocean, 1)},
        },
        {
          'id': 'd1-graticule',
          'type': 'line',
          'source': 'graticule',
          'paint': {'line-color': 'rgba(255, 255, 255, 0.07)', 'line-width': 0.8},
        },
        // A soft wash under the dots where Circles gather, in the legend's
        // Quiet → Buzzing colours. Fades out as the camera comes in, where the
        // dots alone tell busy from quiet.
        {
          'id': MinimalGlobeIds.heatLayer,
          'type': 'heatmap',
          'source': MinimalGlobeIds.circles,
          'maxzoom': handover ? GlobeConfig.heatFadeEnd : 6,
          'paint': {
            'heatmap-weight': _byActivity(0.2, 1),
            'heatmap-intensity': [
              'interpolate',
              ['linear'],
              ['zoom'],
              0,
              heat.intensity.$1,
              4,
              heat.intensity.$2,
              if (handover) ...[GlobeConfig.heatFadeStart, heat.intensity.$2 * 1.2],
              if (handover) ...[GlobeConfig.heatFadeEnd, heat.intensity.$2 * 1.4],
            ],
            'heatmap-radius': [
              'interpolate',
              ['linear'],
              ['zoom'],
              0,
              heat.radius.$1,
              4,
              heat.radius.$2,
              // Main's tightening as the dots take over.
              if (handover) ...[GlobeConfig.heatFadeStart, heat.radius.$2 * 0.8],
              if (handover) ...[GlobeConfig.heatFadeEnd, 16],
            ],
            'heatmap-color': [
              'interpolate',
              ['linear'],
              ['heatmap-density'],
              0,
              'rgba(0, 0, 0, 0)',
              0.2,
              _rgba(D1Colors.heat[0], heat.alphas.$1),
              0.55,
              _rgba(D1Colors.heat[1], heat.alphas.$2),
              1,
              _rgba(D1Colors.heat[2], heat.alphas.$3),
            ],
            'heatmap-opacity': [
              'interpolate',
              ['linear'],
              ['zoom'],
              0,
              heat.opacity.$1,
              4,
              heat.opacity.$2,
              if (handover) ...[GlobeConfig.heatFadeStart, heat.opacity.$2],
              handover ? GlobeConfig.heatFadeEnd : 6,
              0,
            ],
          },
        },
        // Rings that ripple out of the busiest Circles. Invisible until
        // MinimalRipples animates them, so designs without ripples never see it.
        {
          'id': MinimalGlobeIds.rippleLayer,
          'type': 'circle',
          'source': MinimalGlobeIds.circles,
          'filter': [
            '>=',
            ['get', 'activity'],
            rippleMinActivity,
          ],
          'paint': {
            'circle-radius': 9,
            'circle-color': 'rgba(0, 0, 0, 0)',
            'circle-stroke-color': ['get', 'color'],
            'circle-stroke-width': 1.5,
            'circle-stroke-opacity': 0,
          },
        },
        {
          'id': MinimalGlobeIds.haloLayer,
          'type': 'circle',
          'source': MinimalGlobeIds.circles,
          'paint': {
            'circle-color': ['get', 'color'],
            'circle-radius': _byActivity(15, 26),
            'circle-opacity': _fadeIn(handover, _byActivity(0.10, 0.30)),
            'circle-blur': 0.55,
          },
        },
        {
          'id': MinimalGlobeIds.dotLayer,
          'type': 'circle',
          'source': MinimalGlobeIds.circles,
          'paint': {
            'circle-color': ['get', 'color'],
            'circle-radius': 9,
            // Quiet Circles sit back; busy ones are full strength.
            'circle-opacity': _fadeIn(handover, _byActivity(0.45, 1)),
            'circle-stroke-width': 2,
            'circle-stroke-color': _rgba(D1Colors.onAccent, 1),
            'circle-stroke-opacity': _fadeIn(handover, 1),
          },
        },
        // Under the heat the dots are invisible, so this near-invisible circle
        // keeps each Circle tappable there, as main's point hit layer does.
        if (handover)
          {
            'id': MinimalGlobeIds.hitLayer,
            'type': 'circle',
            'source': MinimalGlobeIds.circles,
            'maxzoom': GlobeConfig.markerSolidZoom,
            'paint': {
              'circle-radius': GlobeConfig.dotTapRadius,
              'circle-color': '#000000',
              'circle-opacity': 0.01,
            },
          },
        {
          'id': MinimalGlobeIds.selectedLayer,
          'type': 'circle',
          'source': MinimalGlobeIds.selected,
          'paint': {
            'circle-radius': 14,
            'circle-color': 'rgba(0, 0, 0, 0)',
            'circle-stroke-width': 2,
            'circle-stroke-color': _rgba(D1Colors.text, 0.9),
          },
        },
      ],
    });

/// The Circles, coloured by [colorOf], with `activity` 0–1 from their
/// members relative to the busiest.
String minimalPointsGeoJson(
  Iterable<CommunityPoint> points,
  Color Function(CommunityPoint) colorOf,
) {
  final busiest = points.fold<int>(1, (m, p) => math.max(m, p.category.membersCount));
  return _collection([
    for (final p in points)
      _point(p, {
        'id': p.id,
        'color': cssHex(colorOf(p)),
        'activity': math.sqrt(p.category.membersCount) / math.sqrt(busiest),
      }),
  ]);
}

String minimalSelectedGeoJson(CommunityPoint? p) =>
    _collection([if (p != null) _point(p, const {})]);

/// With [handover], [paint] only from where main's dots appear: nothing
/// below [GlobeConfig.heatFadeStart], full by [GlobeConfig.markerSolidZoom].
/// Without it, [paint] as is.
Object _fadeIn(bool handover, Object paint) => !handover
    ? paint
    : [
        'interpolate',
        ['linear'],
        ['zoom'],
        GlobeConfig.heatFadeStart,
        0,
        GlobeConfig.markerSolidZoom,
        paint,
      ];

List<Object> _byActivity(num quiet, num buzzing) => [
  'interpolate',
  ['linear'],
  ['get', 'activity'],
  0,
  quiet,
  1,
  buzzing,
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

String _rgba(Color c, double alpha) =>
    'rgba(${(c.r * 255).round()}, ${(c.g * 255).round()}, ${(c.b * 255).round()}, $alpha)';
