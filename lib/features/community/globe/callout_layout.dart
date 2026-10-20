/// Which Circles get a callout plate and where. Port of RN
/// `utils/calloutLayout.ts`.
///
/// Works in screen space with the origin at the map's centre, from its own
/// projection of the camera: cheap enough to run over every Circle several
/// times a second, and close enough to Mapbox's for keeping plates apart.
/// Where plates are actually drawn comes from Mapbox (`pixelsForCoordinates`).
library;

import 'dart:math' as math;
import 'dart:ui';

import 'callout_geometry.dart';
import 'community_geo.dart';

typedef CalloutCamera = ({double lng, double lat, double zoom, double bearing});

const double _tile = 512;
const double _deg = math.pi / 180;

/// The globe hands over to flat Mercator across this zoom range, as Mapbox's
/// own projection does.
const double _globeUntilZoom = 5;
const double _mercatorFromZoom = 6;

/// Points this close to the horizon count as round the back: their plate
/// would be squashed against the limb.
const double _minFacing = 0.15;

const double _collisionPad = 6;
const double _ringClearance = 12;
const double _ringPad = 4;
const int _maxCandidates = 200;

/// Most plates on screen at once.
const int maxCallouts = 60;

/// Which Circles are worth naming at a zoom, before anything is placed:
/// zoomed out only the biggest; by zoom 8 every one (RN
/// `LABEL_MIN_MEMBERS_BY_ZOOM`).
const List<(double, double)> _labelMinMembersByZoom = [
  (2, 500),
  (3.5, 300),
  (5, 150),
  (6, 50),
  (7, 5),
  (8, 0),
];

double labelMinMembers(double zoom) {
  const stops = _labelMinMembersByZoom;
  if (zoom <= stops.first.$1) return stops.first.$2;
  for (var i = 1; i < stops.length; i++) {
    final (zoomAt, members) = stops[i];
    if (zoom <= zoomAt) {
      final (prevZoom, prevMembers) = stops[i - 1];
      final t = (zoom - prevZoom) / (zoomAt - prevZoom);
      return prevMembers + (members - prevMembers) * t;
    }
  }
  return stops.last.$2;
}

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
Offset? Function(double lng, double lat) makeProjector(CalloutCamera camera) {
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
  CalloutCamera camera,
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

class PlacedCallout {
  const PlacedCallout(this.point, this.placement);

  final CommunityPoint point;
  final CalloutPlacement placement;
}

String calloutTitle(CommunityPoint p) => p.category.name.toUpperCase();

bool _overlaps(Rect a, Rect b, double pad) =>
    !(a.right + pad < b.left ||
        a.left - pad > b.right ||
        a.bottom + pad < b.top ||
        a.top - pad > b.bottom);

bool _within(Rect a, Rect screen) =>
    a.left >= screen.left &&
    a.right <= screen.right &&
    a.top >= screen.top &&
    a.bottom <= screen.bottom;

typedef _Line = ({Offset from, Offset to});

/// Sampled rather than solved exactly: plenty for boxes this size.
bool _segmentHits(_Line line, Rect box, double pad) {
  const steps = 24;
  for (var i = 0; i <= steps; i++) {
    final p = Offset.lerp(line.from, line.to, i / steps)!;
    if (p.dx >= box.left - pad &&
        p.dx <= box.right + pad &&
        p.dy >= box.top - pad &&
        p.dy <= box.bottom + pad) {
      return true;
    }
  }
  return false;
}

/// Gives each Circle, most important first, the first spot around it where
/// its words stay on screen and clear of every plate, line and ring already
/// placed, or leaves it unlabelled.
///
/// Order: the selection, then the "in view" focus, then plates already on
/// screen ([keepIds], so panning doesn't make labels blink as bigger Circles
/// scroll past), then by members. With [freeze] (mid-gesture), plates already
/// shown keep their spot instead of being re-seated every pass.
List<PlacedCallout> pickCallouts({
  required Iterable<CommunityPoint> points,
  required CalloutCamera camera,
  required Size size,
  String? selectedId,
  String? focusId,
  Set<String> keepIds = const {},
  Map<String, CalloutPlacement> keepPlacements = const {},
  bool freeze = false,
  int max = maxCallouts,
}) {
  if (max <= 0 || size.isEmpty) return const [];
  final screen = Rect.fromCenter(center: Offset.zero, width: size.width, height: size.height);
  final visible = pointsInView(points, camera, size);
  if (visible.isEmpty) return const [];

  int rank(CommunityPoint p) {
    if (p.id == selectedId) return 0;
    if (p.id == focusId) return 1;
    if (keepIds.contains(p.id)) return 2;
    return 3;
  }

  final ordered = [...visible]
    ..sort(
      (a, b) => rank(a.point) != rank(b.point)
          ? rank(a.point) - rank(b.point)
          : a.point.category.membersCount != b.point.category.membersCount
          ? b.point.category.membersCount - a.point.category.membersCount
          : a.point.id.compareTo(b.point.id),
    );

  final placed = <PlacedCallout>[];
  final takenBoxes = <Rect>[];
  final takenLines = <_Line>[];

  // Slides a vertical plate in off the screen edge, as long as its straight
  // line still lands under the words.
  double edgeShiftFor(Offset at, double width, CalloutText text) {
    final half = calloutFootprint(defaultPlacement, width, text).text.width / 2;
    final left = at.dx - half;
    final right = at.dx + half;
    final shift = left < screen.left
        ? screen.left - left
        : right > screen.right
        ? screen.right - right
        : 0.0;
    return shift.abs() > calloutMaxShift(width, text) ? 0 : shift;
  }

  CalloutPlacement withShift(CalloutPlacement p, double shift) {
    if (p.angle.abs() != 90) return p;
    if (shift != 0) return CalloutPlacement(p.angle, p.distance, shift);
    return p.shift != null ? CalloutPlacement(p.angle, p.distance) : p;
  }

  ({Rect words, _Line line}) footprintAt(
    Offset at,
    CalloutPlacement p,
    double width,
    CalloutText text,
  ) {
    final f = calloutFootprint(p, width, text);
    return (words: f.text.shift(at), line: (from: at, to: at + f.lineEnd));
  }

  ({Rect words, _Line line})? roomFor(
    Offset at,
    CalloutPlacement p,
    double width,
    CalloutText text,
  ) {
    final room = footprintAt(at, p, width, text);
    if (!_within(room.words, screen)) return null;
    if (takenBoxes.any((t) => _overlaps(room.words, t, _collisionPad))) return null;
    if (takenBoxes.any((t) => _segmentHits(room.line, t, 0))) return null;
    if (takenLines.any((l) => _segmentHits(l, room.words, _collisionPad))) return null;
    return room;
  }

  for (final (:point, :at) in ordered.take(_maxCandidates)) {
    if (placed.length >= max) break;
    final id = point.id;
    final ring = Rect.fromCenter(center: at, width: _ringClearance * 2, height: _ringClearance * 2);
    final isSelected = id == selectedId;
    final isPinned = isSelected || id == focusId;
    final kept = keepPlacements[id];
    final frozen = freeze && kept != null;

    if (!isPinned && !frozen && takenBoxes.any((t) => _overlaps(ring, t, _ringPad))) continue;

    final CalloutText text = (title: calloutTitle(point), meta: null, open: isSelected);
    final width = calloutPlateWidth(text.title, open: isSelected);

    CalloutPlacement? chosen;
    ({Rect words, _Line line})? room;
    if (frozen) {
      chosen = kept;
      room = footprintAt(at, kept, width, text);
    } else {
      final shift = edgeShiftFor(at, width, text);
      final candidates = kept != null && !kept.sameSpot(defaultPlacement)
          ? [defaultPlacement, kept, ...calloutPlacements.skip(1)]
          : calloutPlacements;
      for (final candidate in candidates) {
        final p = withShift(candidate, shift);
        final fits = roomFor(at, p, width, text);
        if (fits != null) {
          chosen = p;
          room = fits;
          break;
        }
      }
    }

    // The selection and the focus always get a plate, even overlapping.
    if (chosen == null && isPinned) {
      chosen = withShift(kept ?? defaultPlacement, edgeShiftFor(at, width, text));
      room = footprintAt(at, chosen, width, text);
    }
    if (chosen == null || room == null) continue;
    // Same spot as before: keep the old object so the plate doesn't rebuild.
    if (kept != null && !identical(kept, chosen) && kept.samePlacement(chosen)) chosen = kept;

    placed.add(PlacedCallout(point, chosen));
    takenBoxes
      ..add(room.words)
      ..add(ring);
    takenLines.add(room.line);
  }
  return placed;
}
