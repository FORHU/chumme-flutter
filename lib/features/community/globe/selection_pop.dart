import 'package:flutter/animation.dart';
import 'package:flutter/scheduler.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'globe_layers.dart';
import 'globe_style.dart';

/// The selection ring pops in: starts small, overshoots, settles (RN
/// `SelectedCommunityLayer`, 420ms from 0.4). Like the pulse rings, the
/// scale is written into the layer each frame; a frame still in flight is
/// skipped rather than queued.
class SelectionPop {
  SelectionPop(TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
  }

  static const _duration = Duration(milliseconds: 420);
  static const _from = 0.4;

  late final Ticker _ticker;
  MapboxMap? _map;
  bool _inFlight = false;

  /// Replays the pop on [map]; [reducedMotion] shows the ring at full size.
  void play(MapboxMap map, {required bool reducedMotion}) {
    _map = map;
    _ticker.stop();
    if (reducedMotion) {
      _write(1);
      return;
    }
    _write(_from);
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final t = (elapsed.inMicroseconds / _duration.inMicroseconds).clamp(0.0, 1.0);
    if (t >= 1) {
      _ticker.stop();
      _write(1);
      return;
    }
    if (_inFlight) return;
    _write(_from + (1 - _from) * Curves.easeOutBack.transform(t));
  }

  Future<void> _write(double k) async {
    final map = _map;
    if (map == null) return;
    _inFlight = true;
    try {
      await map.style.setStyleLayerProperty(
        GlobeConfig.selectedLayerId,
        'circle-radius',
        selectedRingRadius(k),
      );
    } catch (_) {
      _ticker.stop(); // the style went away
    } finally {
      _inFlight = false;
    }
  }

  void dispose() => _ticker.dispose();
}
