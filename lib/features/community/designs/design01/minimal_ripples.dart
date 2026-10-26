import 'dart:async';
import 'dart:convert';

import 'package:flutter/scheduler.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../../../core/logging/logger.dart';
import 'minimal_globe_style.dart';

/// Rings rippling out of the busiest Circles on the minimal globe, after
/// globe.gl's `ringsData`: a thin ring grows from the dot and fades as it
/// goes. Drives [MinimalGlobeIds.rippleLayer] the way `PulseRings` drives the
/// main globe's pulse, but at ~15fps (plenty for a slow ring) and with one
/// native call per frame. One frame in flight at a time; paused by Flutter
/// whenever the globe is off screen.
class MinimalRipples {
  MinimalRipples(TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
  }

  static const _periodMs = 2200;
  static const _frame = Duration(milliseconds: 66);
  static const _fromRadius = 9.0;
  static const _toRadius = 30.0;
  static const _peakOpacity = 0.7;

  late final Ticker _ticker;
  MapboxMap? _map;
  Duration _lastFrame = Duration.zero;
  bool _inFlight = false;

  /// Starts rippling on [map]. The globe calls this only on the whole globe,
  /// after it has been left alone a moment, and never under reduced motion.
  void start(MapboxMap map) {
    _map = map;
    if (_ticker.isActive) return;
    _lastFrame = Duration.zero;
    _ticker.start();
  }

  /// Stops, with the rings hidden rather than frozen mid-ripple.
  void stop() {
    if (!_ticker.isActive) return;
    _ticker.stop();
    final map = _map;
    if (map != null) unawaited(_set(map, 1)); // phase 1: fully faded
  }

  Future<void> _tick(Duration elapsed) async {
    final map = _map;
    if (map == null || _inFlight || elapsed - _lastFrame < _frame) return;
    _lastFrame = elapsed;
    await _set(map, (elapsed.inMilliseconds % _periodMs) / _periodMs);
  }

  Future<void> _set(MapboxMap map, double phase) async {
    _inFlight = true;
    try {
      // Ease out: fast from the dot, slowing as it fades.
      final t = 1 - (1 - phase) * (1 - phase);
      await map.style.setStyleLayerProperties(
        MinimalGlobeIds.rippleLayer,
        jsonEncode({
          'paint': {
            'circle-radius': _fromRadius + (_toRadius - _fromRadius) * t,
            'circle-stroke-opacity': _peakOpacity * (1 - phase),
          },
        }),
      );
    } catch (e, st) {
      // Most likely the style was swapped out from under the layer.
      Log.error('[Design01Globe] Ripple frame failed', e, st);
      _ticker.stop();
    } finally {
      _inFlight = false;
    }
  }

  void dispose() => _ticker.dispose();
}
