import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;

import '../../../core/logging/logger.dart';
import '../globe/globe_projection.dart';
import '../globe/community_geo.dart';
import '../globe/globe_style.dart';
import 'circles_palette.dart';
import 'circles_globe_standin.dart';
import 'circles_globe_style.dart';

/// The Circles globe: Mapbox Standard's faded theme (night or day with the
/// app's mode), a faint graticule, a glow at each Circle's centre, and dots
/// that show only the busiest Circles zoomed out and the rest zoomed in.
/// No clusters or callouts; the screen's sheets do the naming.
///
/// The screen drives the camera through a `GlobalKey<CirclesGlobeState>`
/// ([CirclesGlobeState.flyTo], [CirclesGlobeState.recenter]).
class CirclesGlobe extends StatefulWidget {
  const CirclesGlobe({
    super.key,
    required this.points,
    required this.colorOf,
    required this.selectedId,
    required this.onSelect,
    required this.onLongPress,
    required this.onInViewChanged,
    this.lift = 0,
    this.topInset = 0,
    this.idleSpin = false,
    this.onZoomedOutChanged,
    this.onBrowseBoundsChanged,
  });

  final List<CommunityPoint> points;
  final Color Function(CommunityPoint) colorOf;

  /// Ringed on the map.
  final String? selectedId;

  /// A dot was tapped, or empty globe (null).
  final ValueChanged<CommunityPoint?> onSelect;
  final ValueChanged<CommunityPoint> onLongPress;

  /// The Circles on screen once the camera rests, busiest first.
  final ValueChanged<List<CommunityPoint>> onInViewChanged;

  /// How far above the middle of the map the globe sits, clear of what floats
  /// over its bottom. Done with camera padding, so flights land there too.
  /// Read on the first layout.
  final double lift;

  /// The strip a see-through header covers at the top. The map draws under
  /// it, but the globe is fitted and centred below it.
  final double topInset;

  /// The whole globe turns slowly while nobody touches it; any gesture,
  /// flight or pick stops it until it's been left alone again. Off under
  /// reduced motion.
  final bool idleSpin;

  /// Whether the camera is at (or near) the whole-globe opening zoom, each
  /// time that flips; starts true.
  final ValueChanged<bool>? onZoomedOutChanged;

  final ValueChanged<({double west, double south, double east, double north})?>?
  onBrowseBoundsChanged;

  @override
  State<CirclesGlobe> createState() => CirclesGlobeState();
}

/// Where the globe faces when it opens, and after [CirclesGlobeState.recenter].
const _home = (lng: 40.0, lat: 18.0);

/// Space kept round the whole globe at the opening zoom.
const double _fitMargin = 16;

/// Zoom past the opening one that still counts as "zoomed out".
const double _zoomedOutSlack = 0.35;

/// How long the whole globe is left alone before it starts to turn.
const _spinAfter = Duration(seconds: 4);

/// After a finger lifts or the camera is sent somewhere, how long to wait
/// before reading where it got to. Read again until it holds still, which
/// catches a fling or a flight still under way.
const _settleAfter = Duration(milliseconds: 350);
const _settleMaxReads = 12;

/// The turn, east to west, in degrees per second.
const double _spinDegPerSec = 5;

/// One camera move per this long while turning (~25fps): smooth at this
/// speed, and it keeps the platform channel quiet.
const _spinFrame = Duration(milliseconds: 40);

/// The zoom a picked Circle is brought in to, at least.
const double _focusZoom = 2.6;

class CirclesGlobeState extends State<CirclesGlobe> with TickerProviderStateMixin {
  MapboxMap? _map;
  bool _styleRequested = false;
  bool _ready = false;

  /// Times ours was loaded again after the stock style landed over it.
  int _styleRetries = 0;
  static const _maxStyleRetries = 3;

  /// Made once, on the first layout: MapWidget re-applies a viewport that
  /// isn't identical, which would snap the camera back on every rebuild.
  CameraViewportState? _viewport;
  double _homeZoom = GlobeConfig.defaultZoom;
  bool _zoomedOut = true;

  GlobeCamera _camera = (lng: _home.lng, lat: _home.lat, zoom: GlobeConfig.defaultZoom, bearing: 0);
  Size _size = Size.zero;
  List<String> _lastInView = const [];
  String? _lastPointsJson;
  Future<void> _pointsUpdate = Future.value();

  Timer? _spinWait;
  Timer? _settleTimer;
  int _settleReads = 0;
  int _pointers = 0;
  double _loggedZoom = -1; // TEMP zoom log

  /// A ticker, not a timer, so Flutter pauses the turn by itself whenever the
  /// globe isn't on screen (another tab, a room pushed over it).
  late final Ticker _spinTicker = createTicker(_onSpinTick);
  double _spinFromLng = 0;
  Duration _spinLastFrame = Duration.zero;
  bool _spinInFlight = false;

  bool get _reducedMotion => MediaQuery.disableAnimationsOf(context);

  /// The map less the strip the camera padding keeps clear: what the camera
  /// centres in, and where a Circle counts as in view.
  Size get _viewSize => Size(_size.width, math.max(_size.height - _padding.vertical, 0));

  /// What the camera keeps clear: the header on top, the lift below.
  EdgeInsets get _padding => EdgeInsets.only(top: widget.topInset, bottom: widget.lift * 2);

  CommunityPoint? get _selected =>
      widget.points.where((p) => p.id == widget.selectedId).firstOrNull;

  /// The mode the loaded style was built for.
  Brightness? _brightness;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion(); // the reduced-motion setting may have changed
    final brightness = Theme.brightnessOf(context);
    if (_brightness != null && _brightness != brightness) unawaited(_reloadStyle());
    _brightness = brightness;
  }

  /// Light or dark mode changed: the light preset and fog are baked into the
  /// style, so load it again. The stand-in covers the swap, and the Circles
  /// are pushed again once it's in ([_onStyleLoaded]).
  Future<void> _reloadStyle() async {
    final map = _map;
    if (map == null || !_styleRequested) return;
    _ready = false;
    _styleRetries = 0;
    _touched();
    await map.loadStyleJson(_styleJson());
  }

  String _styleJson() => circlesGlobeStyleJson(palette: CirclesColors.of(context));

  @override
  void dispose() {
    _spinWait?.cancel();
    _settleTimer?.cancel();
    _spinTicker.dispose();
    super.dispose();
  }

  void _syncMotion() => _touched();

  @override
  void didUpdateWidget(CirclesGlobe oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The header grew or shrank (text size, rotation): keep the globe under it.
    if (oldWidget.topInset != widget.topInset || oldWidget.lift != widget.lift) {
      final p = _padding;
      unawaited(
        _map?.setCamera(
          CameraOptions(
            padding: MbxEdgeInsets(top: p.top, left: 0, bottom: p.bottom, right: 0),
          ),
        ),
      );
      _reportInView();
    }
    // A pick stops the turn; letting go of it starts the wait again.
    if (oldWidget.selectedId != widget.selectedId) _touched();
    if (!identical(oldWidget.points, widget.points)) {
      unawaited(_pushPoints());
      _reportInView();
    }
    if (oldWidget.selectedId != widget.selectedId || !identical(oldWidget.points, widget.points)) {
      unawaited(_pushSelected());
    }
  }

  /// Flies to (lng, lat), zooming in to at least [zoom].
  Future<void> flyTo(double lng, double lat, {double zoom = _focusZoom}) async {
    final map = _map;
    if (map == null) return;
    _touched();
    final camera = await map.getCameraState();
    await map.flyTo(
      CameraOptions(
        center: Point(coordinates: Position(lng, lat)),
        zoom: math.max(camera.zoom, zoom),
      ),
      MapAnimationOptions(duration: GlobeConfig.flyMs),
    );
    _scheduleSettle();
  }

  /// Brings (lng, lat) to the middle. From the whole globe it only turns the
  /// globe: no new zoom level means no tiles to fetch and nothing below the
  /// globe to swap. Zoomed in, it flies there as [flyTo] does.
  Future<void> focus(double lng, double lat) async {
    final map = _map;
    if (map == null) return;
    if (!_zoomedOut) return flyTo(lng, lat);
    _touched();
    await map.easeTo(
      CameraOptions(center: Point(coordinates: Position(lng, lat))),
      MapAnimationOptions(duration: 700),
    );
    _scheduleSettle();
  }

  /// Back to the opening view: the whole globe, facing [_home].
  Future<void> recenter() async {
    _touched();
    await _map?.flyTo(
      CameraOptions(
        center: Point(coordinates: Position(_home.lng, _home.lat)),
        zoom: _homeZoom,
        bearing: 0,
      ),
      MapAnimationOptions(duration: GlobeConfig.flyMs),
    );
    _scheduleSettle();
  }

  // ── Idle motion: spin ─────────────────────────────────────────────────

  /// Someone (or something) moved the globe, or it changed zoom: stop the
  /// turn, and start the wait before it comes back. It only comes back on the
  /// whole globe; zoomed in, the wait ends in nothing until the globe is zoomed
  /// out again (which calls this).
  void _touched() {
    if (_spinTicker.isActive) _spinTicker.stop();
    _spinWait?.cancel();
    if (!_ready || !mounted || _reducedMotion) return;
    if (widget.idleSpin) _spinWait = Timer(_spinAfter, _startSpin);
  }

  void _startSpin() {
    if (!mounted || !_zoomedOut || widget.selectedId != null) return;
    _spinFromLng = _camera.lng;
    _spinLastFrame = Duration.zero;
    _spinTicker.start();
  }

  /// Moves by elapsed time, not by frame, so a dropped frame doesn't slow the
  /// turn. The camera is tracked here rather than read back from the map.
  Future<void> _onSpinTick(Duration elapsed) async {
    final map = _map;
    if (map == null || _spinInFlight || elapsed - _spinLastFrame < _spinFrame) return;
    _spinLastFrame = elapsed;
    final lng = _spinFromLng - _spinDegPerSec * elapsed.inMilliseconds / 1000;
    _camera = (lng: lng, lat: _camera.lat, zoom: _camera.zoom, bearing: _camera.bearing);
    _spinInFlight = true;
    try {
      await map.setCamera(CameraOptions(center: Point(coordinates: Position(lng, _camera.lat))));
    } catch (e, st) {
      Log.error('[CirclesGlobe] Spin frame failed', e, st);
      _spinTicker.stop();
    } finally {
      _spinInFlight = false;
    }
  }

  void _liftPointer() {
    _pointers = math.max(_pointers - 1, 0);
    if (_pointers == 0) _scheduleSettle();
  }

  // ── Map setup ─────────────────────────────────────────────────────────────

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    unawaited(map.scaleBar.updateSettings(ScaleBarSettings(enabled: false)));
    unawaited(map.logo.updateSettings(LogoSettings(enabled: false)));
    unawaited(map.attribution.updateSettings(AttributionSettings(enabled: false)));
    unawaited(map.compass.updateSettings(CompassSettings(enabled: false)));
    // Without double-tap zoom the map reports a tap at once, instead of
    // holding it ~300ms to see whether a second tap follows. Pinch still zooms.
    unawaited(
      map.gestures.updateSettings(
        GesturesSettings(doubleTapToZoomInEnabled: false, doubleTouchToZoomOutEnabled: false),
      ),
    );
    unawaited(map.setBounds(CameraBoundsOptions(maxZoom: GlobeConfig.maxZoom)));
    map
      ..addInteraction(TapInteraction.onMap(_onTap))
      ..addInteraction(LongTapInteraction.onMap(_onLongTap));
    _styleRequested = true;
    await map.loadStyleJson(_styleJson());
  }

  Future<void> _onStyleLoaded(StyleLoadedEventData _) async {
    final map = _map;
    if (!_styleRequested || map == null) return;
    // MapWidget loads its stock style on start unless one is already in, and
    // ours isn't yet: it waits on its Standard import. So the stock style can
    // land over ours; told apart by a source only ours has, it's replaced.
    // And on a cold start ours can load without its Standard import at all
    // (seen on Android): only our layers draw, over a bare white globe.
    // Loading it again brings the import in. Both capped, so a style that
    // never takes can't loop; past the cap the globe shows what it has.
    try {
      final stock = !await map.style.styleSourceExists(CirclesGlobeIds.circles);
      final bare = !stock && !await _hasBasemap(map);
      if (stock || bare) {
        final problem = stock ? 'Stock style loaded over ours' : 'Ours loaded without its basemap';
        if (mounted && _styleRetries < _maxStyleRetries) {
          _styleRetries++;
          Log.debug('[CirclesGlobe] $problem; loading ours again ($_styleRetries)');
          await map.loadStyleJson(_styleJson());
          return;
        }
        Log.debug('[CirclesGlobe] $problem; out of retries');
        if (stock) return;
      }
    } catch (e, st) {
      // Carry on: a stand-in that never lifts is worse than one that lifts early.
      Log.error('[CirclesGlobe] Checking the loaded style failed', e, st);
    }
    if (!mounted) return;
    // Before the stand-in lifts: until the light preset is set, a dark-mode
    // first load can show the stock Standard it opened with, lit by day.
    try {
      await map.style.setStyleImportConfigProperties(
        CirclesGlobeIds.basemap,
        circlesBasemapConfig(CirclesColors.of(context)),
      );
    } catch (e, st) {
      Log.error('[CirclesGlobe] Configuring the basemap failed', e, st);
    }
    await _addDotImage(map);
    if (!mounted) return;
    setState(() => _ready = true);
    _lastPointsJson = null;
    _syncMotion();
    await _pushPoints();
    await _pushSelected();
    _reportInView();
  }

  Future<bool> _hasBasemap(MapboxMap map) async =>
      (await map.style.getStyleImports()).any((i) => i?.id == CirclesGlobeIds.basemap);

  /// A new style starts with no images, so the dots' icon goes in on every load.
  Future<void> _addDotImage(MapboxMap map) async {
    final dot = circlesDotImage();
    try {
      await map.style.addStyleImage(
        CirclesGlobeIds.dotImage,
        circlesDotImageScale,
        MbxImage(width: dot.size, height: dot.size, data: dot.data),
        true,
        [],
        [],
        null,
      );
    } catch (e, st) {
      Log.error('[CirclesGlobe] Adding the dot icon failed', e, st);
    }
  }

  Future<void> _pushPoints() {
    // Serialize source writes: a previous camera area's update must not land
    // after the newest one. Compute from the latest camera when dequeued.
    return _pointsUpdate = _pointsUpdate.then((_) async {
      if (!mounted || !_ready) return;
      final local = _zoomedOut || _viewSize.isEmpty
          ? null
          : pointsInView(widget.points, _camera, _viewSize).map((v) => v.point).toList();
      final json = circlesPointsGeoJson(widget.points, widget.colorOf, rankingPoints: local);
      if (json == _lastPointsJson) return;
      await _setSource(CirclesGlobeIds.circles, json);
      if (mounted && _ready) _lastPointsJson = json;
    });
  }

  Future<void> _pushSelected() =>
      _setSource(CirclesGlobeIds.selected, circlesSelectedGeoJson(_selected, widget.colorOf));

  Future<void> _setSource(String id, String json) async {
    if (!_ready) return;
    try {
      final source = await _map?.style.getSource(id);
      if (source is GeoJsonSource) await source.updateGeoJSON(json);
    } catch (e, st) {
      Log.error('[CirclesGlobe] Updating $id failed', e, st);
    }
  }

  // ── Camera ────────────────────────────────────────────────────────────────

  // The camera is read once it comes to rest, not on every frame: a camera
  // listener has the map send an event per frame of every pan and pinch, and
  // nothing here needs the camera mid-gesture. At rest means the map's idle
  // event or, since a running animation can keep the map from ever going idle,
  // a few reads after a finger lifts or a flight starts.

  void _onMapIdle(MapIdleEventData _) => unawaited(_readCamera());

  void _scheduleSettle() {
    _settleReads = 0;
    _settleTimer?.cancel();
    _settleTimer = Timer(_settleAfter, _settle);
  }

  Future<void> _settle() async {
    if (!mounted || _pointers > 0) return; // a finger is down: its lift reschedules
    final moved = await _readCamera();
    if (moved && ++_settleReads < _settleMaxReads && mounted) {
      _settleTimer = Timer(_settleAfter, _settle);
    }
  }

  /// Reads the camera and acts on it; true if it had moved since last read.
  Future<bool> _readCamera() async {
    final map = _map;
    // While turning, the spin tracks the camera itself.
    if (map == null || !_ready || _spinTicker.isActive) return false;
    final state = await map.getCameraState();
    if (!mounted) return false;
    final center = state.center.coordinates;
    final next = (
      lng: center.lng.toDouble(),
      lat: center.lat.toDouble(),
      zoom: state.zoom,
      bearing: state.bearing,
    );
    final moved =
        (next.lng - _camera.lng).abs() > 1e-4 ||
        (next.lat - _camera.lat).abs() > 1e-4 ||
        (next.zoom - _camera.zoom).abs() > 1e-3;
    _camera = next;
    final zoomedOut = state.zoom <= _homeZoom + _zoomedOutSlack;
    // TEMP zoom log: remove once the zoom levels are tuned.
    if ((state.zoom - _loggedZoom).abs() > 0.01) {
      _loggedZoom = state.zoom;
      Log.debug(
        '[Zoom] ${state.zoom.toStringAsFixed(2)} '
        '(opening ${_homeZoom.toStringAsFixed(2)}, '
        '${zoomedOut ? 'zoomed out' : 'zoomed in'} past ${(_homeZoom + _zoomedOutSlack).toStringAsFixed(2)})',
      );
    }
    if (zoomedOut != _zoomedOut) {
      _zoomedOut = zoomedOut;
      // The spin stops zoomed in, and restarts its wait zoomed out.
      _touched();
      widget.onZoomedOutChanged?.call(zoomedOut);
    }
    // Straight away, not after a frame: with the zoom flip above, the parent
    // rebuilds once for both instead of twice in a row.
    _reportInView(deferred: false);
    if (widget.onBrowseBoundsChanged != null && moved) {
      if (zoomedOut) {
        widget.onBrowseBoundsChanged!(null);
      } else {
        final bounds = await map.coordinateBoundsForCamera(
          CameraOptions(
            center: state.center,
            zoom: state.zoom,
            bearing: state.bearing,
            pitch: state.pitch,
            padding: state.padding,
          ),
        );
        if (!mounted) return moved;
        if (bounds.infiniteBounds) {
          widget.onBrowseBoundsChanged!(null);
        } else {
          double wrap(num longitude) => ((longitude + 180) % 360 - 180).toDouble();
          widget.onBrowseBoundsChanged!((
            west: wrap(bounds.southwest.coordinates.lng),
            south: bounds.southwest.coordinates.lat.toDouble().clamp(-90, 90),
            east: wrap(bounds.northeast.coordinates.lng),
            north: bounds.northeast.coordinates.lat.toDouble().clamp(-90, 90),
          ));
        }
      }
    }
    return moved;
  }

  /// [deferred] waits for the end of the frame, for calls made mid-build.
  void _reportInView({bool deferred = true}) {
    if (!_ready || _size.isEmpty) return;
    unawaited(_pushPoints());
    final found = pointsInView(widget.points, _camera, _viewSize).map((v) => v.point).toList()
      ..sort((a, b) => b.category.membersCount.compareTo(a.category.membersCount));
    final ids = [for (final p in found) p.id];
    if (_sameIds(ids, _lastInView)) return;
    _lastInView = ids;
    if (!deferred) return widget.onInViewChanged(found);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onInViewChanged(found);
    });
  }

  static bool _sameIds(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // ── Interaction ───────────────────────────────────────────────────────────

  /// The busiest shown dot within [GlobeConfig.dotTapRadius] of [at]. Dots
  /// left out by the collision aren't rendered, so they can't be hit.
  Future<CommunityPoint?> _hitAt(ScreenCoordinate at) async {
    const r = GlobeConfig.dotTapRadius;
    final hits = await _map!.queryRenderedFeatures(
      RenderedQueryGeometry.fromScreenBox(
        ScreenBox(
          min: ScreenCoordinate(x: at.x - r, y: at.y - r),
          max: ScreenCoordinate(x: at.x + r, y: at.y + r),
        ),
      ),
      RenderedQueryOptions(layerIds: [CirclesGlobeIds.dotLayer, CirclesGlobeIds.selectedDotLayer]),
    );
    CommunityPoint? best;
    for (final hit in hits) {
      final props = hit?.queriedFeature.feature['properties'];
      if (props is! Map) continue;
      final point = widget.points.where((p) => p.id == props['id']).firstOrNull;
      if (point == null) continue;
      if (best == null || point.category.membersCount > best.category.membersCount) best = point;
    }
    return best;
  }

  Future<void> _onTap(MapContentGestureContext context) async {
    if (!_ready) return;
    _touched();
    final point = await _hitAt(context.touchPosition);
    if (point != null) unawaited(HapticFeedback.selectionClick());
    widget.onSelect(point);
  }

  Future<void> _onLongTap(MapContentGestureContext context) async {
    if (!_ready) return;
    final point = await _hitAt(context.touchPosition);
    if (point == null) return;
    unawaited(HapticFeedback.heavyImpact());
    widget.onLongPress(point);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final diameter = math.max(
          math.min(size.width, size.height - _padding.vertical) - _fitMargin * 2,
          120.0,
        );
        if (size != _size) {
          _size = size;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _reportInView();
          });
        }
        final viewport = _viewport ??= () {
          _homeZoom = GlobeConfig.zoomForDiameter(diameter);
          _camera = (lng: _home.lng, lat: _home.lat, zoom: _homeZoom, bearing: 0);
          return CameraViewportState(
            center: Point(coordinates: Position(_home.lng, _home.lat)),
            zoom: _homeZoom,
            padding: _padding,
          );
        }();

        return Stack(
          children: [
            // A plain pointer listener tells the spin someone touched the
            // globe, without the per-frame scroll/zoom events from the map.
            Listener(
              onPointerDown: (_) {
                _pointers++;
                _settleTimer?.cancel();
                _touched();
              },
              onPointerUp: (_) => _liftPointer(),
              onPointerCancel: (_) => _liftPointer(),
              child: MapWidget(
                key: const ValueKey('circles-globe'),
                viewport: viewport,
                onMapCreated: _onMapCreated,
                onStyleLoadedListener: _onStyleLoaded,
                onMapIdleListener: _onMapIdle,
              ),
            ),
            CirclesGlobeStandIn(ready: _ready, padding: _padding, diameter: diameter),
          ],
        );
      },
    );
  }
}
