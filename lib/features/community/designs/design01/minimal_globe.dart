import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;

import '../../../../core/logging/logger.dart';
import '../../globe/callout_layout.dart';
import '../../globe/community_geo.dart';
import '../../globe/globe_style.dart';
import 'design01_palette.dart';
import 'minimal_globe_style.dart';
import 'minimal_ripples.dart';

/// Design 01's globe: flat plum land and water, a faint graticule and one
/// glowing dot per Circle, brighter the busier it is, over a heat wash
/// ([heat]). No clusters or callouts; the screen's sheets do the naming.
///
/// The screen drives the camera through a `GlobalKey<MinimalGlobeState>`
/// ([MinimalGlobeState.flyTo], [MinimalGlobeState.recenter]).
class MinimalGlobe extends StatefulWidget {
  const MinimalGlobe({
    super.key,
    required this.points,
    required this.colorOf,
    required this.selectedId,
    required this.onSelect,
    required this.onLongPress,
    required this.onInViewChanged,
    this.heat = GlobeHeat.subtle,
    this.lift = 0,
    this.topInset = 0,
    this.ripples = false,
    this.idleSpin = false,
    this.heatHandover = false,
    this.onZoomedOutChanged,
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

  /// Read once, when the style loads.
  final GlobeHeat heat;

  /// How far above the middle of the map the globe sits, clear of what floats
  /// over its bottom. Done with camera padding, so flights land there too.
  /// Read on the first layout.
  final double lift;

  /// The strip a see-through header covers at the top. The map draws under
  /// it, but the globe is fitted and centred below it.
  final double topInset;

  /// Heat alone while zoomed out, handing over to the dots close in, as on
  /// the main globe. Read once, when the style loads.
  final bool heatHandover;

  /// Rings ripple out of the busiest Circles ([MinimalRipples]).
  final bool ripples;

  /// The whole globe turns slowly while nobody touches it; any gesture,
  /// flight or pick stops it until it's been left alone again. Off under
  /// reduced motion.
  final bool idleSpin;

  /// Whether the camera is at (or near) the whole-globe opening zoom, each
  /// time that flips; starts true.
  final ValueChanged<bool>? onZoomedOutChanged;

  @override
  State<MinimalGlobe> createState() => MinimalGlobeState();
}

/// Where the globe faces when it opens, and after [MinimalGlobeState.recenter].
const _home = (lng: 40.0, lat: 18.0);

/// Space kept round the whole globe at the opening zoom.
const double _fitMargin = 16;

/// Zoom past the opening one that still counts as "zoomed out".
const double _zoomedOutSlack = 0.35;

/// How long the whole globe is left alone before the ripples start, and
/// before it starts to turn.
const _ripplesAfter = Duration(seconds: 3);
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

class MinimalGlobeState extends State<MinimalGlobe> with TickerProviderStateMixin {
  MapboxMap? _map;
  bool _styleRequested = false;
  bool _ready = false;

  /// Made once, on the first layout: MapWidget re-applies a viewport that
  /// isn't identical, which would snap the camera back on every rebuild.
  CameraViewportState? _viewport;
  double _homeZoom = GlobeConfig.defaultZoom;
  bool _zoomedOut = true;

  CalloutCamera _camera = (
    lng: _home.lng,
    lat: _home.lat,
    zoom: GlobeConfig.defaultZoom,
    bearing: 0,
  );
  Size _size = Size.zero;
  List<String> _lastInView = const [];

  late final _ripples = MinimalRipples(this);
  Timer? _rippleWait;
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion(); // the reduced-motion setting may have changed
  }

  @override
  void dispose() {
    _rippleWait?.cancel();
    _spinWait?.cancel();
    _settleTimer?.cancel();
    _spinTicker.dispose();
    _ripples.dispose();
    super.dispose();
  }

  void _syncMotion() => _touched();

  @override
  void didUpdateWidget(MinimalGlobe oldWidget) {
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
      unawaited(_setSource(MinimalGlobeIds.selected, minimalSelectedGeoJson(_selected)));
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

  // ── Idle motion: ripples and spin ─────────────────────────────────────────

  /// Someone (or something) moved the globe, or it changed zoom: stop the
  /// ripples and the turn, and start the waits before they come back. They
  /// only come back on the whole globe; zoomed in, the waits end in nothing
  /// until the globe is zoomed out again (which calls this).
  void _touched() {
    if (_spinTicker.isActive) _spinTicker.stop();
    _ripples.stop();
    _rippleWait?.cancel();
    _spinWait?.cancel();
    if (!_ready || !mounted || _reducedMotion) return;
    if (widget.ripples) _rippleWait = Timer(_ripplesAfter, _startRipples);
    if (widget.idleSpin) _spinWait = Timer(_spinAfter, _startSpin);
  }

  void _startRipples() {
    final map = _map;
    if (!mounted || map == null || !_zoomedOut) return;
    _ripples.start(map);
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
      Log.error('[Design01Globe] Spin frame failed', e, st);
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
    await map.loadStyleJson(
      minimalGlobeStyleJson(heat: widget.heat, handover: widget.heatHandover),
    );
  }

  Future<void> _onStyleLoaded(StyleLoadedEventData _) async {
    if (!_styleRequested) return;
    setState(() => _ready = true);
    _syncMotion();
    await _pushPoints();
    await _setSource(MinimalGlobeIds.selected, minimalSelectedGeoJson(_selected));
    _reportInView();
  }

  Future<void> _pushPoints() =>
      _setSource(MinimalGlobeIds.circles, minimalPointsGeoJson(widget.points, widget.colorOf));

  Future<void> _setSource(String id, String json) async {
    if (!_ready) return;
    try {
      final source = await _map?.style.getSource(id);
      if (source is GeoJsonSource) await source.updateGeoJSON(json);
    } catch (e, st) {
      Log.error('[Design01Globe] Updating $id failed', e, st);
    }
  }

  // ── Camera ────────────────────────────────────────────────────────────────

  // The camera is read once it comes to rest, not on every frame: a camera
  // listener has the map send an event per frame of every pan and pinch, and
  // nothing here needs the camera mid-gesture. At rest means the map's idle
  // event or, since a running animation (the ripples) keeps the map from ever
  // going idle, a few reads after a finger lifts or a flight starts.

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
      // Ripples and spin stop zoomed in, and restart their wait zoomed out.
      _touched();
      widget.onZoomedOutChanged?.call(zoomedOut);
    }
    // Straight away, not after a frame: with the zoom flip above, the parent
    // rebuilds once for both instead of twice in a row.
    _reportInView(deferred: false);
    return moved;
  }

  /// [deferred] waits for the end of the frame, for calls made mid-build.
  void _reportInView({bool deferred = true}) {
    if (!_ready || _size.isEmpty) return;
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

  Future<CommunityPoint?> _hitAt(ScreenCoordinate at) async {
    final hits = await _map!.queryRenderedFeatures(
      RenderedQueryGeometry.fromScreenCoordinate(at),
      RenderedQueryOptions(
        layerIds: [
          MinimalGlobeIds.dotLayer,
          MinimalGlobeIds.haloLayer,
          if (widget.heatHandover) MinimalGlobeIds.hitLayer,
        ],
      ),
    );
    for (final hit in hits) {
      final props = hit?.queriedFeature.feature['properties'];
      if (props is! Map) continue;
      final point = widget.points.where((p) => p.id == props['id']).firstOrNull;
      if (point != null) return point;
    }
    return null;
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
                key: const ValueKey('design01-globe'),
                viewport: viewport,
                onMapCreated: _onMapCreated,
                onStyleLoadedListener: _onStyleLoaded,
                onMapIdleListener: _onMapIdle,
              ),
            ),
            // A flat stand-in planet until the style is in, so the stock map
            // never flashes.
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _ready ? 0 : 1,
                  duration: const Duration(milliseconds: 300),
                  child: ColoredBox(
                    color: D1Colors.ground,
                    child: Padding(
                      padding: _padding,
                      child: Center(
                        child: Container(
                          width: diameter,
                          height: diameter,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: D1Colors.ocean,
                            boxShadow: [
                              BoxShadow(
                                color: D1Colors.rim.withValues(alpha: 0.25),
                                blurRadius: 24,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
