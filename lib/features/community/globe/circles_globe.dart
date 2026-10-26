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
import 'circle_panels.dart';
import 'community_geo.dart';
import 'globe_layers.dart';
import 'globe_overlays.dart';
import 'globe_panels.dart';
import 'globe_style.dart';
import 'pulse_rings.dart';
import 'selection_pop.dart';

/// The Circles globe: every Circle on a night-side Mapbox globe, heat at low
/// zoom handing over to coloured dots past the cluster zoom. Port of RN
/// `GlobeMapCanvas.tsx`.
///
/// Tap a Circle (dot, plate or list row) to open it in the corner: its rooms,
/// and the Circles sharing its spot. Tap a cluster for the Circles in it.
/// Long-press a Circle to delete it.
///
/// Callout plates are Flutter widgets over the map. The plugin has no view
/// annotations (RN's `MarkerView`), so which Circles get a plate is decided by
/// the declutter pass in `callout_layout.dart`, and where each one is drawn
/// comes from Mapbox's `pixelsForCoordinates` on every camera change.
class CirclesGlobe extends StatefulWidget {
  const CirclesGlobe({
    super.key,
    required this.categories,
    required this.isLoading,
    required this.onOpenRoom,
    required this.onCreateRoom,
    required this.onDeleteRoom,
    required this.onLongPressCircle,
    required this.onCreateCircle,
    this.focusRequest,
  });

  final List<RoomCategory> categories;

  /// Circles are still being fetched: the globe shows its loading skeleton.
  final bool isLoading;
  final ValueChanged<RoomSubCategory> onOpenRoom;
  final ValueChanged<RoomCategory> onCreateRoom;
  final ValueChanged<RoomSubCategory> onDeleteRoom;
  final ValueChanged<RoomCategory> onLongPressCircle;
  final VoidCallback onCreateCircle;

  /// Open and fly to this Circle once it's on the globe (a search pick, a
  /// Circle just created). A new request object asks again.
  final ({String id})? focusRequest;

  @override
  State<CirclesGlobe> createState() => _CirclesGlobeState();
}

/// Inset of the corner panel from the map's edges (RN `OVERLAY_EDGE`).
const double _overlayEdge = 12;

/// Room kept free on the left for the heat legend, so the panel can't grow
/// over it (RN `IN_VIEW_LEGEND_CLEARANCE`).
const double _legendClearance = _overlayEdge + heatLegendW + 8 + _overlayEdge;

/// The legend explains the heat only while the heat is on screen.
const double _legendHideZoom = (GlobeConfig.heatFadeStart + GlobeConfig.heatFadeEnd) / 2;

/// Circles within this many pixels of an opened one count as "here" with it
/// (RN `HEAT_TAP_RADIUS`).
const double _nearbyRadius = 60;

/// The declutter pass runs at most this often mid-gesture; plates already
/// shown keep moving with the map in between.
const _pickThrottle = Duration(milliseconds: 180);

/// The camera counts as settled after holding still this long, if the map's
/// own idle event hasn't come first.
const _settleAfter = Duration(milliseconds: 350);

/// What the corner shows while something is open. A Circle remembers the
/// group it was picked from, for Back.
sealed class _Open {}

final class _OpenCircle extends _Open {
  _OpenCircle(this.point, {this.from});
  final CommunityPoint point;
  final _OpenHere? from;
}

final class _OpenHere extends _Open {
  _OpenHere(this.points, {this.highlightId});
  final List<CommunityPoint> points;
  final String? highlightId;
}

class _CirclesGlobeState extends State<CirclesGlobe> with TickerProviderStateMixin {
  /// The opening camera: zoomed out so the whole globe fits ([_fitDiameter]).
  /// Made once, on the first layout, and then kept: MapWidget re-applies a
  /// viewport that isn't identical, which would snap the camera back on every
  /// rebuild.
  CameraViewportState? _viewport;

  /// How wide the whole globe can be drawn: the map's width or the height left
  /// between the header and the tab bar, whichever is smaller, less a margin.
  static double _fitDiameter(Size size, EdgeInsets obscured) => math.max(
    math.min(size.width, size.height - obscured.vertical) - GlobeConfig.fitMargin * 2,
    120,
  );

  CameraViewportState _openingViewport(double diameter) {
    final zoom = GlobeConfig.zoomForDiameter(diameter);
    // The plates and the "in view" list work from this until the map reports
    // its own camera.
    _camera = (lng: _camera.lng, lat: _camera.lat, zoom: zoom, bearing: 0);
    return CameraViewportState(
      center: Point(coordinates: Position(GlobeConfig.defaultLng, GlobeConfig.defaultLat)),
      zoom: zoom,
    );
  }

  MapboxMap? _map;

  /// Set once the Chumme style JSON has been handed to the map; the first
  /// style-loaded event after that is the one our layers go on.
  bool _customStyleRequested = false;
  bool _ready = false;

  late List<CommunityPoint> _points = placeCommunities(widget.categories);
  _Open? _open;
  ({String id})? _handledFocus;

  late final _pulse = PulseRings(this);
  late final _pop = SelectionPop(this);

  /// Ticks while the open Circle's panel is used, keeping its plate lit.
  final _panelActivity = ValueNotifier<int>(0);

  CommunityPoint? get _selected => switch (_open) {
    _OpenCircle(:final point) => point,
    _ => null,
  };

  // ── Camera ────────────────────────────────────────────────────────────────
  CalloutCamera _camera = (
    lng: GlobeConfig.defaultLng,
    lat: GlobeConfig.defaultLat,
    zoom: GlobeConfig.defaultZoom,
    bearing: 0,
  );

  /// Where the camera last came to rest; the "in view" list reads this so its
  /// rows don't reshuffle under the user's finger mid-pan.
  late CalloutCamera _settledCamera = _camera;
  bool _cameraMoving = false;
  bool _heatVisible = true;
  DateTime _lastPickAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _settleTimer;
  double _loggedZoom = -1; // TEMP zoom log

  /// The map's size, from the last layout.
  Size _size = Size.zero;

  /// The strips the header and the tab bar float over (RN `obscuredTop` /
  /// `obscuredBottom`), from the screen's [MediaQuery] padding. The map draws
  /// under them, but a Circle there isn't one the user can see.
  EdgeInsets _obscured = EdgeInsets.zero;

  /// [pointsInView] minus the strips under the header and the tab bar.
  List<({CommunityPoint point, Offset at})> _visible(
    Iterable<CommunityPoint> points,
    CalloutCamera camera,
  ) => pointsInView(
    points,
    camera,
    _size,
    obscuredTop: _obscured.top,
    obscuredBottom: _obscured.bottom,
  );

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

  bool get _reducedMotion => MediaQuery.disableAnimationsOf(context);

  void _syncPulse() => _pulse.update(
    map: _ready ? _map : null,
    hasHotCircle: _points.any((p) => p.category.membersCount >= PulseRings.hotMembers),
    zoom: _camera.zoom,
    reducedMotion: _reducedMotion,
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
    _pop.dispose();
    _positions.dispose();
    _panelActivity.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(CirclesGlobe old) {
    super.didUpdateWidget(old);
    if (!identical(old.categories, widget.categories)) {
      _points = placeCommunities(widget.categories);
      _open = _reopen(_open);
      _pushData();
      _computeInView();
      _repick(rebuild: false);
    }
    _applyFocusRequest();
  }

  /// The same open panel against a fresh list: Circles that vanished drop out.
  _Open? _reopen(_Open? open) {
    CommunityPoint? find(String id) => _points.where((p) => p.id == id).firstOrNull;
    return switch (open) {
      null => null,
      _OpenCircle(:final point, :final from) => switch (find(point.id)) {
        final p? => _OpenCircle(p, from: _reopen(from) as _OpenHere?),
        null => null,
      },
      _OpenHere(:final points, :final highlightId) => switch ([
        for (final p in points) ?find(p.id),
      ]) {
        final kept when kept.isNotEmpty => _OpenHere(kept, highlightId: highlightId),
        _ => null,
      },
    };
  }

  void _applyFocusRequest() {
    final request = widget.focusRequest;
    if (!_ready || request == null || identical(request, _handledFocus)) return;
    final point = _points.where((p) => p.id == request.id).firstOrNull;
    if (point == null) return; // not placed yet: the next categories update retries
    _handledFocus = request;
    unawaited(_openCircle(point));
  }

  // ── Map setup ─────────────────────────────────────────────────────────────

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    // No map chrome, as RN (`scaleBarEnabled`/`logoEnabled`/`attributionEnabled`
    // false, compass off by default there).
    unawaited(map.scaleBar.updateSettings(ScaleBarSettings(enabled: false)));
    unawaited(map.logo.updateSettings(LogoSettings(enabled: false)));
    unawaited(map.attribution.updateSettings(AttributionSettings(enabled: false)));
    unawaited(map.compass.updateSettings(CompassSettings(enabled: false)));
    unawaited(map.setBounds(CameraBoundsOptions(maxZoom: GlobeConfig.maxZoom)));
    map
      ..addInteraction(TapInteraction.onMap(_onTap))
      ..addInteraction(LongTapInteraction.onMap(_onLongTap));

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
      await addGlobeLayers(_map!.style, visible: _points, selected: _selected);
      if (!mounted) return;
      // Loading a style can move the camera; start from the whole globe again.
      // The loading planet still hides the map, so this doesn't show.
      final viewport = _viewport;
      if (!_ready && viewport != null) {
        await _map!.setCamera(
          CameraOptions(center: viewport.center, zoom: viewport.zoom, bearing: 0, pitch: 0),
        );
        if (!mounted) return;
      }
      setState(() => _ready = true);
      _syncPulse();
      _settle();
      _applyFocusRequest();
    } catch (e, st) {
      Log.error('[Globe] Adding layers failed', e, st);
    }
  }

  Future<void> _pushData() async {
    if (!_ready) return;
    await _setSourceData(GlobeConfig.sourceId, pointsGeoJson(_points));
    await _setSourceData(GlobeConfig.heatSourceId, heatGeoJson(_points));
    await _setSourceData(GlobeConfig.selectedSourceId, pointGeoJson(_selected));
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
    final heatVisible = state.zoom < _legendHideZoom;
    if (heatVisible != _heatVisible) setState(() => _heatVisible = heatVisible);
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
  /// frozen during the gesture, and close an opened Circle that scrolled away.
  void _settle() {
    if (!mounted || !_ready) return;
    // TEMP zoom log: remove once the zoom levels are tuned.
    if ((_camera.zoom - _loggedZoom).abs() > 0.01) {
      _loggedZoom = _camera.zoom;
      Log.debug('[Zoom] ${_camera.zoom.toStringAsFixed(2)} (main globe)');
    }
    _cameraMoving = false;
    _settledCamera = _camera;
    _computeInView();

    final selected = _selected;
    if (selected != null && _visible([selected], _camera).isEmpty) {
      unawaited(_close());
      return; // _close repicks
    }
    _repick();
  }

  void _computeInView() {
    final found = _visible(_points, _settledCamera).map((v) => v.point).toList()..sort(_byMembers);
    _inView = (items: found.take(inViewMax).toList(), total: found.length);
  }

  static int _byMembers(CommunityPoint a, CommunityPoint b) =>
      a.category.membersCount != b.category.membersCount
      ? b.category.membersCount - a.category.membersCount
      : a.id.compareTo(b.id);

  /// Decides which Circles wear a plate, and where.
  void _repick({bool rebuild = true}) {
    if (!_ready || _size.isEmpty) return;
    final selectedId = _selected?.id;
    // The list's top row gets a plate too, so the list and the map agree; not
    // while a panel is open, which owns the naming then.
    final pinnedFocus = _open == null ? _focusedId : null;
    final minMembers = labelMinMembers(_camera.zoom);
    final next = pickCallouts(
      points: _points.where(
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
          // The plugin hands that over in logical pixels (-1 / devicePixelRatio),
          // so any negative counts; an on-screen point never has one. Without
          // this the plate lands on the map's top-left corner.
          if (s == null || s.x < 0 || s.y < 0 || project(p.lng, p.lat) == null) continue;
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

  /// The Circle or cluster under a touch, from the hit layers.
  Future<({CommunityPoint? circle, Map<String?, Object?>? cluster})> _hitAt(
    ScreenCoordinate at,
  ) async {
    final hits = await _map!.queryRenderedFeatures(
      RenderedQueryGeometry.fromScreenCoordinate(at),
      RenderedQueryOptions(
        layerIds: [
          GlobeConfig.dotLayerId,
          GlobeConfig.pointHitLayerId,
          GlobeConfig.clusterHitLayerId,
        ],
      ),
    );
    CommunityPoint? circle;
    Map<String?, Object?>? cluster;
    for (final hit in hits) {
      final feature = hit?.queriedFeature.feature;
      final props = feature?['properties'];
      if (feature == null || props is! Map) continue;
      if (props.containsKey('point_count')) {
        cluster ??= feature;
      } else {
        circle ??= _points.where((p) => p.id == props['id']).firstOrNull;
      }
    }
    return (circle: circle, cluster: cluster);
  }

  Future<void> _onTap(MapContentGestureContext context) async {
    if (_map == null || !_ready) return;
    final hit = await _hitAt(context.touchPosition);
    if (hit.circle case final circle?) return _openCircle(circle);
    if (hit.cluster case final cluster?) return _openCluster(cluster);
    if (_open != null) await _close();
  }

  /// Long-press a Circle on the map to delete it, as in RN.
  Future<void> _onLongTap(MapContentGestureContext context) async {
    if (_map == null || !_ready) return;
    final circle = (await _hitAt(context.touchPosition)).circle;
    if (circle == null) return;
    unawaited(HapticFeedback.heavyImpact());
    widget.onLongPressCircle(circle.category);
  }

  /// "What's here": the Circles inside a tapped cluster, busiest first.
  Future<void> _openCluster(Map<String?, Object?> cluster) async {
    unawaited(HapticFeedback.lightImpact());
    final leaves = await _map!.getGeoJsonClusterLeaves(GlobeConfig.sourceId, cluster, 100, 0);
    final ids = {
      for (final f in leaves.featureCollection ?? const <Map<String?, Object?>?>[])
        if (f?['properties'] case final Map<dynamic, dynamic> props) props['id'],
    };
    final here = _points.where((p) => ids.contains(p.id)).toList()..sort(_byMembers);
    if (here.isEmpty || !mounted) return;
    await _setOpen(_OpenHere(here));
  }

  /// A plate or ring: open that Circle, or close it if it's the open one.
  void _onPlateTap(CommunityPoint point) =>
      unawaited(point.id == _selected?.id ? _close() : _openCircle(point));

  void _onInViewSelect(CommunityPoint point) {
    unawaited(HapticFeedback.mediumImpact());
    unawaited(_openCircle(point));
  }

  void _onFocusChange(String? id) {
    if (id == _focusedId) return;
    _focusedId = id;
    final focused = id == null ? null : _points.where((p) => p.id == id).firstOrNull;
    unawaited(_setSourceData(GlobeConfig.focusSourceId, pointGeoJson(focused)));
    _repick();
  }

  /// The Circles close enough to [point] on screen to share its spot.
  List<CommunityPoint> _nearby(CommunityPoint point) {
    final project = makeProjector(_camera);
    final at = project(point.lng, point.lat);
    if (at == null) return const [];
    return [
      for (final p in _points)
        if (p.id != point.id)
          if (project(p.lng, p.lat) case final other? when (other - at).distance <= _nearbyRadius)
            p,
    ]..sort(_byMembers);
  }

  Future<void> _openCircle(CommunityPoint point, {_OpenHere? from}) async {
    await _setOpen(_OpenCircle(point, from: from));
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

  Future<void> _close() => _setOpen(null);

  Future<void> _setOpen(_Open? open) async {
    final wasSelected = _selected?.id;
    // The list gives way to the panel, so nothing is focused; the list reports
    // its top row again when it comes back.
    if (open != null && _focusedId != null) {
      _focusedId = null;
      unawaited(_setSourceData(GlobeConfig.focusSourceId, pointGeoJson(null)));
    }
    setState(() => _open = open);
    _repick();
    final selected = _selected;
    if (selected?.id == wasSelected) return;
    await _setSourceData(GlobeConfig.selectedSourceId, pointGeoJson(selected));
    if (selected != null && _map != null) _pop.play(_map!, reducedMotion: _reducedMotion);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final obscured = MediaQuery.paddingOf(context);
        if (size != _size || obscured != _obscured) {
          _size = size;
          _obscured = obscured;
          // Picking needs the size; run once the frame that has it is done.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _computeInView();
            _repick();
          });
        }
        final loading = !_ready || widget.isLoading;
        final empty = !loading && _points.isEmpty;
        // Bottom overlays sit on the tab bar, not under it.
        final overlayBottom = _overlayEdge + obscured.bottom;
        final globeDiameter = _fitDiameter(size, obscured);
        final viewport = _viewport ??= _openingViewport(globeDiameter);

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            MapWidget(
              key: const ValueKey('circles-globe'),
              styleUri: MapboxStyles.DARK,
              viewport: viewport,
              onMapCreated: _onMapCreated,
              onStyleLoadedListener: _onStyleLoaded,
              onCameraChangeListener: _onCameraChanged,
              onMapIdleListener: _onMapIdle,
            ),
            if (_ready) Positioned.fill(child: _plates()),
            // The legend shares the bottom edge with the corner panel, so it
            // steps aside while a Circle or a group is open.
            if (!loading && !empty && _heatVisible && _open == null)
              Positioned(left: _overlayEdge, bottom: overlayBottom, child: const HeatLegend()),
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: loading
                    // The planet hides the stock map until the Chumme style is in.
                    ? GlobeLoadingOverlay(
                        showPlanet: !_ready,
                        planetDiameter: globeDiameter,
                        legendBottom: overlayBottom,
                      )
                    : const SizedBox.shrink(),
              ),
            ),
            if (empty)
              Positioned(
                left: 16,
                right: 16,
                bottom: overlayBottom,
                child: GlobeEmptyCard(onCreate: widget.onCreateCircle),
              ),
            Positioned(
              right: _overlayEdge,
              bottom: overlayBottom,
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
        onLongPress: () => widget.onLongPressCircle(c.point.category),
        activity: open ? _panelActivity : null,
      ),
    );
  }

  Widget? _panel(Size size) {
    if (!_ready || _points.isEmpty) return null;
    final width = math.min(panelMaxW, size.width - _overlayEdge * 2);
    return switch (_open) {
      _OpenCircle(:final point, :final from) => () {
        final nearby = from == null ? _nearby(point) : const <CommunityPoint>[];
        return CircleDetailPanel(
          key: ValueKey('circle-${point.id}'),
          point: point,
          width: width,
          onClose: _close,
          onBack: from == null ? null : () => _setOpen(from),
          nearbyCount: nearby.length,
          onShowNearby: () => _setOpen(_OpenHere([point, ...nearby], highlightId: point.id)),
          onOpenRoom: widget.onOpenRoom,
          onCreateRoom: () => widget.onCreateRoom(point.category),
          onDeleteRoom: widget.onDeleteRoom,
          onActivity: () => _panelActivity.value++,
        );
      }(),
      final _OpenHere here => CirclesHerePanel(
        key: ValueKey('here-${here.points.first.id}-${here.points.length}'),
        points: here.points,
        highlightId: here.highlightId,
        width: width,
        onClose: _close,
        onSelect: (p) => _openCircle(p, from: here),
      ),
      null => InViewPanel(
        key: const ValueKey('in-view'),
        items: _inView.items,
        total: _inView.total,
        width: math.max(inViewMinW, math.min(inViewW, size.width - _legendClearance)),
        focusedId: _focusedId,
        collapsed: _inViewCollapsed,
        onToggleCollapsed: () => setState(() => _inViewCollapsed = !_inViewCollapsed),
        onFocusChange: _onFocusChange,
        onSelect: _onInViewSelect,
        onLongPress: (p) => widget.onLongPressCircle(p.category),
      ),
    };
  }
}
