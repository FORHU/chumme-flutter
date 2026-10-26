import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../../app/env.dart';
import '../../../ds/tokens.dart';
import 'community_geo.dart';
import 'globe_style.dart';
import 'pulse_rings.dart';

/// Every source and layer the Circles globe adds on top of the base style,
/// bottom to top: clouds, heat, the clustered Circles (hit targets, pulse
/// rings, dots), the selection ring and the "in view" focus ring. Port of the
/// layer half of RN `components/globe/StaticLayers.tsx` + `AnimatedLayers.tsx`.
///
/// Callout plates aren't here: they're Flutter widgets over the map.
Future<void> addGlobeLayers(
  StyleManager style, {
  required List<CommunityPoint> visible,
  required CommunityPoint? selected,
}) async {
  if (Env.owmApiKey.isNotEmpty) {
    await style.addSource(
      RasterSource(
        id: GlobeConfig.cloudSourceId,
        tiles: [
          'https://tile.openweathermap.org/map/clouds_new/{z}/{x}/{y}.png?appid=${Env.owmApiKey}',
        ],
        tileSize: 256,
        // OWM serves cloud tiles only up to z10.
        maxzoom: 10,
      ),
    );
    await style.addLayer(
      RasterLayer(
        id: GlobeConfig.cloudLayerId,
        sourceId: GlobeConfig.cloudSourceId,
        rasterOpacityExpression: [
          'interpolate',
          ['linear'],
          ['zoom'],
          0,
          0.55,
          5,
          0.35,
          9,
          0,
        ],
        rasterBrightnessMax: 1,
        rasterContrast: 0.15,
      ),
    );
  }

  await style.addSource(GeoJsonSource(id: GlobeConfig.heatSourceId, data: heatGeoJson(visible)));
  await style.addLayer(
    HeatmapLayer(
      id: GlobeConfig.heatLayerId,
      sourceId: GlobeConfig.heatSourceId,
      maxZoom: GlobeConfig.heatFadeEnd,
      heatmapWeightExpression: [
        'interpolate',
        ['linear'],
        [
          'sqrt',
          ['get', 'membersCount'],
        ],
        0,
        0.15,
        8,
        0.5,
        25,
        1,
      ],
      heatmapIntensityExpression: [
        'interpolate',
        ['linear'],
        ['zoom'],
        0,
        0.8,
        4,
        1.6,
        GlobeConfig.heatFadeStart,
        2.0,
        GlobeConfig.heatFadeEnd,
        2.4,
      ],
      heatmapRadiusExpression: [
        'interpolate',
        ['linear'],
        ['zoom'],
        0,
        14,
        3,
        26,
        5,
        34,
        GlobeConfig.heatFadeStart,
        28,
        GlobeConfig.heatFadeEnd,
        16,
      ],
      heatmapColorExpression: [
        'interpolate',
        ['linear'],
        ['heatmap-density'],
        ...heatRamp,
      ],
      heatmapOpacityExpression: [
        'interpolate',
        ['linear'],
        ['zoom'],
        0,
        0.85,
        GlobeConfig.heatFadeStart,
        0.8,
        GlobeConfig.heatFadeEnd,
        0,
      ],
    ),
  );

  await style.addSource(
    GeoJsonSource(
      id: GlobeConfig.sourceId,
      data: pointsGeoJson(visible),
      cluster: true,
      clusterRadius: GlobeConfig.clusterRadius,
      clusterMaxZoom: GlobeConfig.clusterMaxZoom,
    ),
  );

  const isCluster = ['has', 'point_count'];
  const isCommunity = ['!', isCluster];
  final fadeIn = [
    'interpolate',
    ['linear'],
    ['zoom'],
    GlobeConfig.heatFadeStart,
    0,
    GlobeConfig.markerSolidZoom,
    1,
  ];

  // Near-invisible hit targets: clusters, and lone Circles under the heat.
  await style.addLayer(
    CircleLayer(
      id: GlobeConfig.clusterHitLayerId,
      sourceId: GlobeConfig.sourceId,
      filter: isCluster,
      circleRadiusExpression: [
        'interpolate',
        ['linear'],
        ['zoom'],
        0,
        30,
        4,
        55,
        GlobeConfig.heatFadeStart,
        GlobeConfig.clusterRadius,
      ],
      circleColor: ChummePalette.black.toARGB32(),
      circleOpacity: 0.01,
    ),
  );
  await style.addLayer(
    CircleLayer(
      id: GlobeConfig.pointHitLayerId,
      sourceId: GlobeConfig.sourceId,
      filter: isCommunity,
      circleRadius: GlobeConfig.dotTapRadius,
      circleColor: ChummePalette.black.toARGB32(),
      circleOpacity: 0.01,
    ),
  );

  // Under the dots, so they draw on top of their own ring.
  await style.addLayer(PulseRings.layer(GlobeConfig.sourceId));

  await style.addLayer(
    CircleLayer(
      id: GlobeConfig.dotLayerId,
      sourceId: GlobeConfig.sourceId,
      filter: isCommunity,
      minZoom: GlobeConfig.heatFadeStart,
      circleRadiusExpression: dotRadius(1),
      circleColorExpression: ['get', 'color'],
      circleOpacityExpression: fadeIn,
      circleStrokeColor: ChummePalette.white.toARGB32(),
      circleStrokeWidth: 1,
      circleStrokeOpacityExpression: fadeIn,
    ),
  );

  await style.addSource(
    GeoJsonSource(id: GlobeConfig.selectedSourceId, data: pointGeoJson(selected)),
  );
  await style.addLayer(
    CircleLayer(
      id: GlobeConfig.selectedLayerId,
      sourceId: GlobeConfig.selectedSourceId,
      circleRadiusExpression: selectedRingRadius(1),
      circleColorExpression: ['get', 'color'],
      circleOpacity: 0.25,
      circleStrokeColorExpression: ['get', 'color'],
      circleStrokeWidth: 2,
    ),
  );

  // The "in view" list's top row (RN `FocusedCommunityLayer`): a source of
  // its own, unclustered, so it shows at any zoom.
  await style.addSource(GeoJsonSource(id: GlobeConfig.focusSourceId, data: pointGeoJson(null)));
  List<Object> focusRadius(double pad0, double pad4, double pad8) => [
    'interpolate',
    ['linear'],
    ['zoom'],
    0,
    [
      '+',
      [
        '*',
        ['get', 'size'],
        0.45,
      ],
      pad0,
    ],
    4,
    [
      '+',
      [
        '*',
        ['get', 'size'],
        0.6,
      ],
      pad4,
    ],
    8,
    [
      '+',
      [
        '*',
        ['get', 'size'],
        0.8,
      ],
      pad8,
    ],
  ];
  await style.addLayer(
    CircleLayer(
      id: GlobeConfig.focusGlowLayerId,
      sourceId: GlobeConfig.focusSourceId,
      circleRadiusExpression: focusRadius(18, 20, 22),
      circleColorExpression: ['get', 'color'],
      circleOpacity: 0.4,
      circleBlur: 0.6,
      circleStrokeWidth: 0,
    ),
  );
  await style.addLayer(
    CircleLayer(
      id: GlobeConfig.focusRingLayerId,
      sourceId: GlobeConfig.focusSourceId,
      circleRadiusExpression: focusRadius(8, 10, 12),
      circleOpacity: 0,
      circleStrokeColorExpression: ['get', 'color'],
      circleStrokeWidth: 2,
      circleStrokeOpacity: 0.95,
    ),
  );
}

/// The selection ring's radius around a Circle of `size`, scaled by [k]; the
/// pop-in animation drives [k] from small to 1.
List<Object> selectedRingRadius(double k) => [
  '+',
  [
    '*',
    ['get', 'size'],
    0.6 * k,
  ],
  8 * k,
];
