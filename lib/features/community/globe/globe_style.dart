import 'dart:math' as math;

/// Camera and hit-test constants for the Circles globe.
abstract final class GlobeConfig {
  /// The starting camera's zoom until the map's size is known and the whole
  /// globe can be fitted ([zoomForDiameter]).
  static const defaultZoom = 1.6;

  /// The zoom at which the globe is [diameter] points across: Mapbox draws it
  /// with radius worldSize / 2π, where worldSize = 512 · 2^zoom.
  static double zoomForDiameter(double diameter) => math.log(math.pi * diameter / 512) / math.ln2;
  static const maxZoom = 11.0;

  static const flyMs = 1200;

  /// How far from a dot a tap still picks it, so a dot can be tapped without
  /// landing exactly on it.
  static const dotTapRadius = 22.0;
}
