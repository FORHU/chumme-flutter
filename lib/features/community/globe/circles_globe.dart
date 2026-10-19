import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../../app/env.dart';
import '../../../core/logging/logger.dart';
import '../data/room_category.dart';
import 'community_geo.dart';
import 'globe_style.dart';

/// The Circles globe: every Circle on a night-side Mapbox globe, heat at low
/// zoom handing over to coloured dots past the cluster zoom. Port of RN
/// `GlobeMapCanvas.tsx`, first pass.
///
/// Ported: globe + night atmosphere + basemap palette, heatmap, clustering
/// with tap-to-expand, dots and name labels, tap a Circle to select it (ring +
/// card), live clouds, search filtering.
/// Not yet: pulse rings, the HUD callout plates and in-view list, long-press
/// delete, the heat legend, zoom-to-enter.
class CirclesGlobe extends StatefulWidget {
  const CirclesGlobe({
    super.key,
    required this.categories,
    required this.query,
    required this.onOpen,
  });

  final List<RoomCategory> categories;

  /// The app bar search; non-matching Circles are left off the globe.
  final String query;
  final ValueChanged<RoomCategory> onOpen;

  @override
  State<CirclesGlobe> createState() => _CirclesGlobeState();
}

class _CirclesGlobeState extends State<CirclesGlobe> {
  /// One instance for the widget's life: MapWidget re-applies a viewport that
  /// isn't identical, which would snap the camera back on every rebuild.
  static final _initialViewport = CameraViewportState(
    center: Point(coordinates: Position(GlobeConfig.defaultLng, GlobeConfig.defaultLat)),
    zoom: GlobeConfig.defaultZoom,
  );

  MapboxMap? _map;

  /// Set once the Chumme style JSON has been handed to the map; the first
  /// style-loaded event after that is the one our layers go on.
  bool _customStyleRequested = false;
  bool _ready = false;

  late List<CommunityPoint> _points = placeCommunities(widget.categories);
  CommunityPoint? _selected;

  Iterable<CommunityPoint> get _visible => _points.where((p) => p.category.matches(widget.query));

  @override
  void didUpdateWidget(CirclesGlobe old) {
    super.didUpdateWidget(old);
    if (!identical(old.categories, widget.categories)) {
      _points = placeCommunities(widget.categories);
      final selectedId = _selected?.id;
      _selected = selectedId == null ? null : _points.where((p) => p.id == selectedId).firstOrNull;
    }
    if (!identical(old.categories, widget.categories) || old.query != widget.query) {
      _pushData();
    }
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    unawaited(map.scaleBar.updateSettings(ScaleBarSettings(enabled: false)));
    unawaited(map.setBounds(CameraBoundsOptions(maxZoom: GlobeConfig.maxZoom)));
    map.addInteraction(TapInteraction.onMap(_onTap));

    try {
      final json = await loadGlobeStyleJson(Env.mapboxToken);
      if (!mounted) return;
      _customStyleRequested = true;
      await map.loadStyleJson(json);
    } catch (e, st) {
      // Plain dark-v11 still works; it just lacks the palette and atmosphere.
      Log.error('[Globe] Style JSON failed, falling back to dark-v11', e, st);
      if (!mounted) return;
      _customStyleRequested = true;
      await map.loadStyleURI(MapboxStyles.DARK);
      await map.style.setProjection(StyleProjection(name: StyleProjectionName.globe));
    }
  }

  Future<void> _onStyleLoaded(StyleLoadedEventData _) async {
    if (!_customStyleRequested) return;
    try {
      await _addLayers();
      if (mounted) setState(() => _ready = true);
    } catch (e, st) {
      Log.error('[Globe] Adding layers failed', e, st);
    }
  }

  Future<void> _addLayers() async {
    final style = _map!.style;
    final visible = _visible.toList();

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
        circleColor: Colors.black.toARGB32(),
        circleOpacity: 0.01,
      ),
    );
    await style.addLayer(
      CircleLayer(
        id: GlobeConfig.pointHitLayerId,
        sourceId: GlobeConfig.sourceId,
        filter: isCommunity,
        circleRadius: GlobeConfig.dotTapRadius,
        circleColor: Colors.black.toARGB32(),
        circleOpacity: 0.01,
      ),
    );

    await style.addLayer(
      CircleLayer(
        id: GlobeConfig.dotLayerId,
        sourceId: GlobeConfig.sourceId,
        filter: isCommunity,
        minZoom: GlobeConfig.heatFadeStart,
        circleRadiusExpression: [
          'interpolate',
          ['linear'],
          ['zoom'],
          GlobeConfig.heatFadeStart,
          [
            '*',
            ['get', 'size'],
            0.3,
          ],
          8,
          [
            '*',
            ['get', 'size'],
            0.45,
          ],
          GlobeConfig.maxZoom,
          [
            '*',
            ['get', 'size'],
            0.55,
          ],
        ],
        circleColorExpression: ['get', 'color'],
        circleOpacityExpression: fadeIn,
        circleStrokeColor: Colors.white.toARGB32(),
        circleStrokeWidth: 1,
        circleStrokeOpacityExpression: fadeIn,
      ),
    );

    await style.addSource(
      GeoJsonSource(id: GlobeConfig.selectedSourceId, data: selectedGeoJson(_selected)),
    );
    await style.addLayer(
      CircleLayer(
        id: GlobeConfig.selectedLayerId,
        sourceId: GlobeConfig.selectedSourceId,
        circleRadiusExpression: [
          '+',
          [
            '*',
            ['get', 'size'],
            0.6,
          ],
          8,
        ],
        circleColorExpression: ['get', 'color'],
        circleOpacity: 0.25,
        circleStrokeColorExpression: ['get', 'color'],
        circleStrokeWidth: 2,
      ),
    );

    // Stand-in for RN's callout plates until those are ported.
    await style.addLayer(
      SymbolLayer(
        id: GlobeConfig.labelLayerId,
        sourceId: GlobeConfig.sourceId,
        filter: isCommunity,
        minZoom: GlobeConfig.markerSolidZoom,
        textFieldExpression: ['get', 'name'],
        textSize: 11,
        textColor: Colors.white.toARGB32(),
        textHaloColor: Colors.black.toARGB32(),
        textHaloWidth: 1.2,
        textOffset: [0, 1.2],
        textAnchor: TextAnchor.TOP,
      ),
    );
  }

  Future<void> _pushData() async {
    if (!_ready) return;
    final visible = _visible.toList();
    await _setSourceData(GlobeConfig.sourceId, pointsGeoJson(visible));
    await _setSourceData(GlobeConfig.heatSourceId, heatGeoJson(visible));
    await _setSourceData(GlobeConfig.selectedSourceId, selectedGeoJson(_selected));
  }

  Future<void> _setSourceData(String sourceId, String json) async {
    final source = await _map?.style.getSource(sourceId);
    if (source is GeoJsonSource) await source.updateGeoJSON(json);
  }

  Future<void> _onTap(MapContentGestureContext context) async {
    final map = _map;
    if (map == null || !_ready) return;

    final hits = await map.queryRenderedFeatures(
      RenderedQueryGeometry.fromScreenCoordinate(context.touchPosition),
      RenderedQueryOptions(
        layerIds: [
          GlobeConfig.dotLayerId,
          GlobeConfig.pointHitLayerId,
          GlobeConfig.clusterHitLayerId,
        ],
      ),
    );

    Map<String?, Object?>? community;
    Map<String?, Object?>? cluster;
    for (final hit in hits) {
      final feature = hit?.queriedFeature.feature;
      final props = feature?['properties'];
      if (feature == null || props is! Map) continue;
      if (props.containsKey('point_count')) {
        cluster ??= feature;
      } else {
        community ??= feature;
      }
    }

    if (community != null) {
      final id = (community['properties'] as Map)['id'];
      final point = _points.where((p) => p.id == id).firstOrNull;
      if (point != null) await _select(point);
      return;
    }

    if (cluster != null) {
      unawaited(HapticFeedback.lightImpact());
      final expansion = await map.getGeoJsonClusterExpansionZoom(GlobeConfig.sourceId, cluster);
      final zoom = double.tryParse(expansion.value ?? '') ?? GlobeConfig.focusZoom;
      final coords = (cluster['geometry'] as Map)['coordinates'] as List;
      await map.flyTo(
        CameraOptions(
          center: Point(coordinates: Position(coords[0] as num, coords[1] as num)),
          zoom: math.min(zoom + 0.5, GlobeConfig.maxZoom),
        ),
        MapAnimationOptions(duration: GlobeConfig.flyMs),
      );
      return;
    }

    if (_selected != null) await _select(null);
  }

  Future<void> _select(CommunityPoint? point) async {
    setState(() => _selected = point);
    await _setSourceData(GlobeConfig.selectedSourceId, selectedGeoJson(point));
    if (point == null) return;

    unawaited(HapticFeedback.selectionClick());
    final map = _map!;
    final camera = await map.getCameraState();
    await map.flyTo(
      CameraOptions(
        center: Point(coordinates: Position(point.lng, point.lat)),
        zoom: math.max(camera.zoom, GlobeConfig.focusZoom),
      ),
      MapAnimationOptions(duration: GlobeConfig.flyMs),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Stack(
      children: [
        MapWidget(
          key: const ValueKey('circles-globe'),
          styleUri: MapboxStyles.DARK,
          viewport: _initialViewport,
          onMapCreated: _onMapCreated,
          onStyleLoadedListener: _onStyleLoaded,
        ),
        // Covers the stock dark-v11 that loads before the Chumme style.
        IgnorePointer(
          ignoring: _ready,
          child: AnimatedOpacity(
            opacity: _ready ? 0 : 1,
            duration: const Duration(milliseconds: 400),
            child: const ColoredBox(
              color: Color(0xFF08080E),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        ),
        if (selected != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: _SelectedCard(
              point: selected,
              onOpen: () => widget.onOpen(selected.category),
              onClose: () => _select(null),
            ),
          ),
      ],
    );
  }
}

class _SelectedCard extends StatelessWidget {
  const _SelectedCard({required this.point, required this.onOpen, required this.onClose});

  final CommunityPoint point;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cat = point.category;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: point.color,
              child: Text(cat.emojiIcon ?? '🌍', style: const TextStyle(fontSize: 18)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    cat.name,
                    style: t.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${cat.membersCount} ${cat.membersCount == 1 ? 'member' : 'members'}',
                    style: t.bodySmall,
                  ),
                ],
              ),
            ),
            FilledButton(onPressed: onOpen, child: const Text('Open')),
            IconButton(onPressed: onClose, icon: const Icon(Icons.close), tooltip: 'Close'),
          ],
        ),
      ),
    );
  }
}
