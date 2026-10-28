/// Where the Circles fall on screen for a camera. Works in screen space with
/// the origin at the map's centre, from its own projection of the camera: cheap
/// enough to run over every Circle each time the camera rests, and close enough
/// to Mapbox's to tell which are in view.
library;

import 'dart:math' as math;
import 'dart:ui';

import 'community_geo.dart';

typedef GlobeCamera = ({double lng, double lat, double zoom, double bearing});

const double _tile = 512;
const double _deg = math.pi / 180;

/// The globe hands over to flat Mercator across this zoom range, as Mapbox's
/// own projection does.
const double _globeUntilZoom = 5;
const double _mercatorFromZoom = 6;

/// Points this close to the horizon count as round the back: they'd be
/// squashed against the limb.
const double _minFacing = 0.15;

double _smoothstep(double edge0, double edge1, double x) {
  final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Clamped short of the poles, where Mercator is unbounded.
double _mercatorY(double lat, double scale) {
  final s = math.sin(lat * _deg).clamp(-0.9999, 0.9999);
  return (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * scale;
}

/// Projects (lng, lat) to screen offset from the map's centre, or null for a
/// point round the back of the globe.
Offset? Function(double lng, double lat) makeProjector(GlobeCamera camera) {
  final scale = _tile * math.pow(2, camera.zoom);
  final radius = scale / (2 * math.pi);
  final sinLat0 = math.sin(camera.lat * _deg);
  final cosLat0 = math.cos(camera.lat * _deg);
  final mercatorY0 = _mercatorY(camera.lat, scale);
  final t = _smoothstep(_globeUntilZoom, _mercatorFromZoom, camera.zoom);
  final bearing = camera.bearing * _deg;
  final cosB = math.cos(bearing);
  final sinB = math.sin(bearing);

  return (lng, lat) {
    final dLng = (((lng - camera.lng) % 360) + 540) % 360 - 180;
    var x = 0.0;
    var y = 0.0;
    if (t < 1) {
      final cosLat = math.cos(lat * _deg);
      final sinLat = math.sin(lat * _deg);
      final cosDLng = math.cos(dLng * _deg);
      final facing = sinLat0 * sinLat + cosLat0 * cosLat * cosDLng;
      if (facing < _minFacing) return null;
      x = radius * cosLat * math.sin(dLng * _deg);
      y = -radius * (cosLat0 * sinLat - sinLat0 * cosLat * cosDLng);
    }
    if (t > 0) {
      final mx = dLng / 360 * scale;
      final my = _mercatorY(lat, scale) - mercatorY0;
      x += (mx - x) * t;
      y += (my - y) * t;
    }
    return Offset(x * cosB + y * sinB, -x * sinB + y * cosB);
  };
}

/// The Circles on screen, with their projected offsets. [obscuredTop] and
/// [obscuredBottom] trim strips covered by overlays.
List<({CommunityPoint point, Offset at})> pointsInView(
  Iterable<CommunityPoint> points,
  GlobeCamera camera,
  Size size, {
  double obscuredTop = 0,
  double obscuredBottom = 0,
}) {
  if (size.isEmpty) return const [];
  final project = makeProjector(camera);
  final halfW = size.width / 2;
  final top = -size.height / 2 + obscuredTop;
  final bottom = size.height / 2 - obscuredBottom;
  return [
    for (final point in points)
      if (project(point.lng, point.lat) case final at?)
        if (at.dx.abs() <= halfW && at.dy >= top && at.dy <= bottom) (point: point, at: at),
  ];
}
