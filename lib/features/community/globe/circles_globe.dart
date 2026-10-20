import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;

import '../../../app/env.dart';
import '../../../core/logging/logger.dart';
import '../data/room_category.dart';
import 'callout_layout.dart';
import 'callout_plate.dart';
import 'community_geo.dart';
import 'globe_panels.dart';
import 'globe_style.dart';
import 'pulse_rings.dart';

/// The Circles globe: every Circle on a night-side Mapbox globe, heat at low
/// zoom handing over to coloured dots past the cluster zoom. Port of RN
/// `GlobeMapCanvas.tsx`.
///
/// Ported: globe + night atmosphere + basemap palette, heatmap, clustering
/// with tap-to-expand, dots, pulse rings on busy Circles, HUD callout plates
/// (decluttered), the "in view" list with its focus ring, tap a Circle to
/// select it (ring + corner card), live clouds, search filtering.
///
/// Callout plates are Flutter widgets over the map. The plugin has no view
/// annotations (RN's `MarkerView`), so which Circles get a plate is decided by
/// the declutter pass in `callout_layout.dart`, and where each one is drawn
/// comes from Mapbox's `pixelsForCoordinates` on every camera change.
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

/// Inset of the corner panel from the map's edges (RN `OVERLAY_EDGE`).
const double _overlayEdge = 12;

/// Room kept free on the left for the heat legend (RN
/// `IN_VIEW_LEGEND_CLEARANCE`), so the panel can't grow over it.
const double _legendClearance = _overlayEdge + 132 + 8 + _overlayEdge;

/// The declutter pass runs at most this often mid-gesture; plates already
/// shown keep moving with the map in between.
const _pickThrottle = Duration(milliseconds: 180);

/// The camera counts as settled after holding still this long, if the map's
/// own idle event hasn't come first.
const _settleAfter = Duration(milliseconds: 350);

class _CirclesGlobeState extends State<CirclesGlobe> with SingleTickerProviderStateMixin {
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

  late final _pulse = PulseRings(this);

  // ── Camera ────────────────────────────────────────────────────────────────
  CalloutCamera _camera = (
    lng: GlobeConfig.defaultLng,
    lat: GlobeConfig.defaultLat,
    zoom: GlobeConfig.defaultZoom,
    bearing: 0,
  );

  /// Where the camera last came to rest; the "in view" list reads this so
  /// its rows don't reshuffle under the user's finger mid-pan.
  late CalloutCamera _settledCamera = _camera;
  bool _cameraMoving = false;
  DateTime _lastPickAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _settleTimer;

  /// The map's size, from the last layout.
  Size _size = Size.zero;

  // ── Callouts ──────────────────────────────────────────────────────────────
  List<PlacedCallout> _callouts = const [];

  /// Each plate's ring, in map-local logical pixels. Its own notifier so a
  /// camera frame repositions the plates without rebuilding the screen.
  final _positions = ValueNotifier<Map<String, Offset>>(const {});
  bool _positionsInFlight = false;
  bool _positionsDirty = false;

  // ── "In view" list ────────────────────────────────────────────────────────
  ({List<CommunityPoint> items, int total}) _inView = (items: const [], total: 0);
  bool _inViewCollapsed = false;

  /// The row at the top of the list, marked on the map with a ring.
  String? _focusedId;

  Iterable<CommunityPoint> get _visible => _points.where((p) => p.category.matches(widget.query));

  void _syncPulse() => _pulse.update(
    map: _ready ? _map : null,
    hasHotCircle: _visible.any((p) => p.category.membersCount >= PulseRings.hotMembers),
    zoom: _camera.zoom,
    reducedMotion: MediaQuery.disableAnimationsOf(context),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse(); // reduced-motion setting may have changed
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    _pulse.dispose();
    _positions.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(CirclesGlobe old) {
    super.didUpdateWidget(old);
    final categoriesChanged = !identical(old.categories, widget.categories);
    if (categoriesChanged) {
      _points = placeCommunities(widget.categories);
      final selectedId = _selected?.id;
      _selected = selectedId == null ? null : _points.where((p) => p.id == selectedId).firstOrNull;
    }
    if (categoriesChanged || old.query != widget.query) {
      _pushData();
      _computeInView();
      _repick(rebuild: false);
    }
  }

  // ── Map setup ─────────────────────────────────────────────────────────────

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
      if (!mounted) return;
      setState(() => _ready = true);
      _syncPulse();
      _settle();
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

    // The "in view" list's top row (RN `FocusedCommunityLayer`): a source of
    // its own, unclustered, so it shows at any zoom.
    await style.addSource(
      GeoJsonSource(id: GlobeConfig.focusSourceId, data: selectedGeoJson(null)),
    );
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

  Future<void> _pushData() async {
    if (!_ready) return;
    final visible = _visible.toList();
    await _setSourceData(GlobeConfig.sourceId, pointsGeoJson(visible));
    await _setSourceData(GlobeConfig.heatSourceId, heatGeoJson(visible));
    await _setSourceData(GlobeConfig.selectedSourceId, selectedGeoJson(_selected));
    if (mounted) _syncPulse();
  }

  Future<void> _setSourceData(String sourceId, String json) async {
    if (!_ready) return;
    final source = await _map?.style.getSource(sourceId);
    if (source is GeoJsonSource) await source.updateGeoJSON(json);
  }

  // ── Camera tracking ───────────────────────────────────────────────────────

  void _onCameraChanged(CameraChangedEventData event) {
    final state = event.cameraState;
    final center = state.center.coordinates;
    _camera = (
      lng: center.lng.toDouble(),
      lat: center.lat.toDouble(),
      zoom: state.zoom,
      bearing: state.bearing,
    );
    _syncPulse();
    if (!_ready) return;

    _cameraMoving = true;
    _settleTimer?.cancel();
    _settleTimer = Timer(_settleAfter, _settle);

    final now = DateTime.now();
    if (now.difference(_lastPickAt) >= _pickThrottle) {
      _lastPickAt = now;
      _repick();
    }
    _refreshPositions();
  }

  void _onMapIdle(MapIdleEventData _) {
    _settleTimer?.cancel();
    _settle();
  }

  /// The camera came to rest: refresh the "in view" list, re-seat the plates
  /// frozen during the gesture, and close a selection that scrolled away.
  void _settle() {
    if (!mounted || !_ready) return;
    _cameraMoving = false;
    _settledCamera = _camera;
    _computeInView();

    final selected = _selected;
    if (selected != null && pointsInView([selected], _camera, _size).isEmpty) {
      unawaited(_select(null, fly: false));
      return; // _select repicks
    }
    _repick();
  }

  void _computeInView() {
    final found = pointsInView(_visible, _settledCamera, _size).map((v) => v.point).toList()
      ..sort(
        (a, b) => a.category.membersCount != b.category.membersCount
            ? b.category.membersCount - a.category.membersCount
            : a.id.compareTo(b.id),
      );
    _inView = (items: found.take(inViewMax).toList(), total: found.length);
  }

  /// Decides which Circles wear a plate, and where.
  void _repick({bool rebuild = true}) {
    if (!_ready || _size.isEmpty) return;
    final selectedId = _selected?.id;
    // The list's top row gets a plate too, so the list and the map agree;
    // not while a Circle is open, which owns the naming then.
    final pinnedFocus = selectedId == null ? _focusedId : null;
    final minMembers = labelMinMembers(_camera.zoom);
    final next = pickCallouts(
      points: _visible.where(
        (p) => p.category.membersCount >= minMembers || p.id == selectedId || p.id == pinnedFocus,
      ),
      camera: _camera,
      size: _size,
      selectedId: selectedId,
      focusId: pinnedFocus,
      keepIds: {for (final c in _callouts) c.point.id},
      keepPlacements: {for (final c in _callouts) c.point.id: c.placement},
      freeze: _cameraMoving,
    );
    if (rebuild) {
      setState(() => _callouts = next);
    } else {
      _callouts = next;
    }
    _refreshPositions();
  }

  /// Asks Mapbox where each plate's Circle is on screen. One request at a
  /// time: a camera frame that arrives mid-request just marks the result
  /// stale, and the loop asks again with the latest plates.
  Future<void> _refreshPositions() async {
    final map = _map;
    if (map == null || !_ready) return;
    if (_positionsInFlight) {
      _positionsDirty = true;
      return;
    }
    _positionsInFlight = true;
    try {
      do {
        _positionsDirty = false;
        final callouts = _callouts;
        final project = makeProjector(_camera);
        if (callouts.isEmpty) {
          _positions.value = const {};
          break;
        }
        final screen = await map.pixelsForCoordinates([
          for (final c in callouts) Point(coordinates: Position(c.point.lng, c.point.lat)),
        ]);
        if (!mounted) return;
        final next = <String, Offset>{};
        for (var i = 0; i < callouts.length && i < screen.length; i++) {
          final s = screen[i];
          final p = callouts[i].point;
          // (-1, -1) is Mapbox for "not on screen"; the projector also drops
          // Circles sliding round the horizon, whose plates would pile on the limb.
          if (s == null || (s.x == -1 && s.y == -1) || project(p.lng, p.lat) == null) continue;
          next[p.id] = Offset(s.x, s.y);
        }
        _positions.value = next;
      } while (_positionsDirty);
    } catch (e, st) {
      Log.error('[Globe] Plate positions failed', e, st);
    } finally {
      _positionsInFlight = false;
    }
  }

  // ── Interaction ───────────────────────────────────────────────────────────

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

  /// A plate or ring: open that Circle, or close it if it's the open one.
  void _onPlateTap(CommunityPoint point) =>
      unawaited(_select(point.id == _selected?.id ? null : point));

  void _onInViewSelect(CommunityPoint point) {
    unawaited(HapticFeedback.mediumImpact());
    unawaited(_select(point));
  }

  void _onFocusChange(String? id) {
    if (id == _focusedId) return;
    _focusedId = id;
    final focused = id == null ? null : _points.where((p) => p.id == id).firstOrNull;
    unawaited(_setSourceData(GlobeConfig.focusSourceId, selectedGeoJson(focused)));
    _repick();
  }

  Future<void> _select(CommunityPoint? point, {bool fly = true}) async {
    // The list gives way to the selection's card, so nothing is focused; the
    // list reports its top row again when it comes back.
    if (point != null && _focusedId != null) {
      _focusedId = null;
      unawaited(_setSourceData(GlobeConfig.focusSourceId, selectedGeoJson(null)));
    }
    setState(() => _selected = point);
    _repick();
    await _setSourceData(GlobeConfig.selectedSourceId, selectedGeoJson(point));
    if (point == null || !fly) return;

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

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (size != _size) {
          _size = size;
          // Picking needs the size; run once the frame that has it is done.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _computeInView();
            _repick();
          });
        }

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            MapWidget(
              key: const ValueKey('circles-globe'),
              styleUri: MapboxStyles.DARK,
              viewport: _initialViewport,
              onMapCreated: _onMapCreated,
              onStyleLoadedListener: _onStyleLoaded,
              onCameraChangeListener: _onCameraChanged,
              onMapIdleListener: _onMapIdle,
            ),
            if (_ready) Positioned.fill(child: _plates()),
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
            Positioned(
              right: _overlayEdge,
              bottom: _overlayEdge,
              child: GlobePanelSwitcher(child: _panel(size)),
            ),
          ],
        );
      },
    );
  }

  Widget _plates() {
    final selectedId = _selected?.id;
    return ValueListenableBuilder<Map<String, Offset>>(
      valueListenable: _positions,
      builder: (context, positions, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          for (final c in _callouts)
            if (positions[c.point.id] case final at?)
              _positionedPlate(c, at, open: c.point.id == selectedId),
        ],
      ),
    );
  }

  Widget _positionedPlate(PlacedCallout c, Offset at, {required bool open}) {
    final frame = CalloutPlate.frameFor(c.point, c.placement, open: open);
    return Positioned(
      key: ValueKey(c.point.id),
      left: at.dx - frame.ringAt.dx,
      top: at.dy - frame.ringAt.dy,
      width: frame.size.width,
      height: frame.size.height,
      child: CalloutPlate(
        point: c.point,
        placement: c.placement,
        open: open,
        onTap: () => _onPlateTap(c.point),
      ),
    );
  }

  Widget? _panel(Size size) {
    if (!_ready || _points.isEmpty) return null;
    final selected = _selected;
    if (selected != null) {
      return SelectedCirclePanel(
        key: ValueKey('selected-${selected.id}'),
        point: selected,
        width: math.min(panelMaxW, size.width - _overlayEdge * 2),
        onOpen: () => widget.onOpen(selected.category),
        onClose: () => _select(null),
      );
    }
    return InViewPanel(
      key: const ValueKey('in-view'),
      items: _inView.items,
      total: _inView.total,
      searching: widget.query.trim().isNotEmpty,
      width: math.max(inViewMinW, math.min(inViewW, size.width - _legendClearance)),
      focusedId: _focusedId,
      collapsed: _inViewCollapsed,
      onToggleCollapsed: () => setState(() => _inViewCollapsed = !_inViewCollapsed),
      onFocusChange: _onFocusChange,
      onSelect: _onInViewSelect,
    );
  }
}
