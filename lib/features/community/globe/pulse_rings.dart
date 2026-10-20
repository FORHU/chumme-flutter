import 'package:flutter/scheduler.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../../core/logging/logger.dart';
import 'globe_style.dart';

/// Sonar pulse under busy Circles: a coloured ring that grows out from the
/// dot and fades as it travels. Port of RN `PulseRingLayer`
/// (`components/globe/AnimatedLayers.tsx`).
///
/// Mapbox style values can't be animated from Flutter directly, so like RN
/// this drives a 0→1 sawtooth and writes the phase into the layer's radius
/// and opacity every [_frame]. Each frame is two platform-channel calls, so
/// the ticker only runs while a ring could be seen (see [update]), and a frame
/// is skipped while the previous one is still in flight rather than queued.
class PulseRings {
  PulseRings(TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
  }

  static const layerId = 'community-pulse';

  /// Only Circles at least this busy pulse, so a sparse globe doesn't strobe.
  static const hotMembers = 5;

  /// Below this the ring's opacity ramp holds it at 0 anyway.
  static const minZoom = 4.0;

  static const _periodMs = 1900;

  /// How far the ring grows past the dot at full travel (1 + this = max scale).
  static const _growth = 2.5;

  /// ~20fps: smooth for a ring this slow, and spares low-end devices.
  static const _frame = Duration(milliseconds: 50);

  late final Ticker _ticker;
  MapboxMap? _map;
  Duration _lastFrame = Duration.zero;
  bool _inFlight = false;

  /// The layer at phase 0. Add it below the dots so they draw on top.
  static CircleLayer layer(String sourceId) => CircleLayer(
    id: layerId,
    sourceId: sourceId,
    filter: [
      'all',
      [
        '!',
        ['has', 'point_count'],
      ],
      [
        '>=',
        ['get', 'membersCount'],
        hotMembers,
      ],
    ],
    circleRadiusExpression: _radius(0),
    circleColorExpression: ['get', 'color'],
    circleBlur: 0.5,
    circleStrokeWidth: 0,
    circleOpacityExpression: _opacity(0),
  );

  static List<Object> _radius(double phase) => dotRadius(1 + phase * _growth);

  /// Brightest at birth, gone by full travel; fades in once zoomed past
  /// [minZoom]. RN's ramp also fades out at 13, past our max zoom of 11.
  static List<Object> _opacity(double phase) {
    final peak = (1 - phase) * 0.5;
    return [
      'interpolate',
      ['linear'],
      ['zoom'],
      minZoom,
      0,
      5.5,
      peak,
      11,
      peak,
      13,
      0,
    ];
  }

  /// Runs the pulse only when it can be seen: the layer is on [map], some
  /// Circle is busy enough, the camera is close enough, and the user hasn't
  /// asked for reduced motion (then the ring holds still as a halo).
  void update({
    required MapboxMap? map,
    required bool hasHotCircle,
    required double zoom,
    required bool reducedMotion,
  }) {
    _map = map;
    final run = map != null && hasHotCircle && zoom >= minZoom && !reducedMotion;
    if (run && !_ticker.isActive) {
      _lastFrame = Duration.zero;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      // The phase freezes where it was. Stopping happens at a zoom where the
      // ring is invisible, so the jump back to 0 on restart isn't seen.
      _ticker.stop();
    }
  }

  Future<void> _tick(Duration elapsed) async {
    final map = _map;
    if (map == null || _inFlight || elapsed - _lastFrame < _frame) return;
    _lastFrame = elapsed;
    _inFlight = true;
    final phase = (elapsed.inMilliseconds % _periodMs) / _periodMs;
    try {
      await Future.wait([
        map.style.setStyleLayerProperty(layerId, 'circle-radius', _radius(phase)),
        map.style.setStyleLayerProperty(layerId, 'circle-opacity', _opacity(phase)),
      ]);
    } catch (e, st) {
      // Most likely the style was swapped out from under the layer.
      Log.error('[Globe] Pulse frame failed', e, st);
      _ticker.stop();
    } finally {
      _inFlight = false;
    }
  }

  void dispose() => _ticker.dispose();
}
