import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/painting.dart' show Color;

import '../../../ds/tokens.dart';

/// Camera, layer and colour constants for the Circles globe. Values match RN
/// `components/globe/globeConfig.ts` and `StaticLayers.tsx` so both apps look
/// the same.
abstract final class GlobeConfig {
  static const sourceId = 'communities';
  static const heatSourceId = 'communities-heat';
  static const selectedSourceId = 'community-selected';
  static const cloudSourceId = 'clouds';

  static const heatLayerId = 'community-heat';
  static const clusterHitLayerId = 'community-cluster-hit';
  static const pointHitLayerId = 'community-point-hit';
  static const dotLayerId = 'community-dot';
  static const focusSourceId = 'community-focus';
  static const focusGlowLayerId = 'community-focus-glow';
  static const focusRingLayerId = 'community-focus-ring';
  static const selectedLayerId = 'community-selected-ring';
  static const cloudLayerId = 'clouds-raster';

  static const defaultLng = 122.0;
  static const defaultLat = 12.0;

  /// RN's opening zoom. The Circles tab opens zoomed out to the whole globe
  /// instead ([zoomForDiameter]); this is only the starting camera's zoom
  /// until the map's size is known.
  static const defaultZoom = 1.6;

  /// Space kept round the whole globe when the Circles tab opens.
  static const fitMargin = 24.0;

  /// The zoom at which the globe is [diameter] points across: Mapbox draws it
  /// with radius worldSize / 2π, where worldSize = 512 · 2^zoom.
  static double zoomForDiameter(double diameter) => math.log(math.pi * diameter / 512) / math.ln2;
  static const maxZoom = 11.0;

  /// Zoom a tap on a lone Circle flies to (RN `FOCUS_ZOOM`).
  static const focusZoom = 8.0;
  static const flyMs = 1200;

  static const clusterMaxZoom = 7.0;
  static const clusterRadius = 40.0;

  /// Heat fades out over [heatFadeStart]→[heatFadeEnd] while the dots fade in.
  static const heatFadeStart = clusterMaxZoom;
  static const heatFadeEnd = clusterMaxZoom + 1;
  static const markerSolidZoom = heatFadeStart + 0.5;

  /// Invisible hit circle around unclustered Circles, so they can be tapped
  /// under the heat before their dot appears (RN `DOT_TAP_RADIUS`).
  static const dotTapRadius = 22.0;
}

/// The community dot's radius by zoom, scaled by [k] (RN `dotRadius`). The
/// pulse ring uses the same ramp scaled up, so it always leaves from the
/// dot's edge.
List<Object> dotRadius(double k) => [
  'interpolate',
  ['linear'],
  ['zoom'],
  GlobeConfig.heatFadeStart,
  [
    '*',
    ['get', 'size'],
    0.3 * k,
  ],
  8,
  [
    '*',
    ['get', 'size'],
    0.45 * k,
  ],
  GlobeConfig.maxZoom,
  [
    '*',
    ['get', 'size'],
    0.55 * k,
  ],
];

/// RN `utils/heatRamp.ts`: the heat colours by density, shared by the map's
/// ramp and the legend so the legend can't describe a different ramp. Density
/// 0 stays transparent, or the whole globe gets the coldest colour.
const List<(double, Color)> heatStops = [
  (0, ChummePalette.transparent),
  (0.12, ChummePalette.heatAura), // cyan aura, 0.55
  (0.28, ChummePalette.heatLime), // lime, 0.85
  (0.48, ChummePalette.heatYellow), // electric yellow
  (0.68, ChummePalette.heatCoral), // coral
  (0.88, ChummePalette.heatScarlet), // scarlet
  (1.0, ChummePalette.heatCore), // crimson core
];

/// [heatStops] as Mapbox's `[stop, colour, stop, colour, …]`.
final List<Object> heatRamp = [
  for (final (density, color) in heatStops) ...[density, _rgba(color)],
];

String _rgba(Color c) =>
    'rgba(${(c.r * 255).round()}, ${(c.g * 255).round()}, '
    '${(c.b * 255).round()}, ${c.a.toStringAsFixed(2)})';

/// RN `BASEMAP`: dark-v11's land and water recoloured.
const _basemapLand = 'hsl(140, 28%, 29%)';
const _basemapWater = 'hsl(205, 55%, 20%)';
const _basemapPark = 'hsl(140, 30%, 33%)';

String _rgb(Color c) =>
    'rgb(${(c.r * 255).round()}, ${(c.g * 255).round()}, ${(c.b * 255).round()})';

/// dark-v11 with the globe projection, the night atmosphere and the Chumme
/// land/water palette baked in.
///
/// The Flutter plugin has no typed setter for the atmosphere (RN's
/// `<Atmosphere>`), and recolouring layers after load flashes the stock
/// palette first, so both go into the style JSON before it is loaded.
Future<String> loadGlobeStyleJson(String accessToken) async {
  final res = await Dio().get<Map<String, dynamic>>(
    'https://api.mapbox.com/styles/v1/mapbox/dark-v11',
    queryParameters: {'access_token': accessToken},
  );
  final style = res.data!;

  // The style's own default camera would move the map off the opening one.
  for (final key in const ['center', 'zoom', 'bearing', 'pitch']) {
    style.remove(key);
  }
  style['projection'] = {'name': 'globe'};
  style['fog'] = {
    'color': _rgb(ChummePalette.globeFog),
    'high-color': _rgb(ChummePalette.globeHorizon),
    'space-color': _rgb(ChummePalette.globeSpace),
    'star-intensity': 0.1,
  };

  const recolor = <String, (String, String)>{
    'land': ('background-color', _basemapLand),
    'national-park': ('fill-color', _basemapPark),
    'landuse': ('fill-color', _basemapPark),
    'water': ('fill-color', _basemapWater),
    'waterway': ('line-color', _basemapWater),
  };
  for (final layer in (style['layers'] as List).cast<Map<String, dynamic>>()) {
    final change = recolor[layer['id']];
    if (change == null) continue;
    (layer['paint'] ??= <String, dynamic>{})[change.$1] = change.$2;
  }

  return jsonEncode(style);
}
