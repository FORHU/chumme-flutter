/// Callout plate geometry: where a plate can sit around its ring, how wide it
/// is, and what it covers. Port of the layout half of RN
/// `components/CommunityCallout.tsx` (+ the line heights in `CalloutHeader`).
///
/// All offsets are relative to the ring (the Circle's coordinate), x right
/// and y down.
library;

import 'dart:math' as math;
import 'dart:ui';

const double plateW = 200;
const double plateMinW = 96;

/// The open (selected) plate's larger name gets more room.
const double plateOpenW = 264;
const double plateH = 52;
const double platePadH = 10;

/// Radius of the ring drawn on the coordinate, and of its touch target.
const double ringR = 9;
const double ringHitR = 22;

const double nameLineH = 18;
const double nameOpenLineH = 22;
const double metaLineH = 14;
const double metaGap = 2;
const double textPadH = 6;
const double textPadV = 2;

/// Estimated per-character widths (12pt Poppins Bold at 1.1 tracking, 16pt at
/// 1.4; the 10pt meta line). Estimated rather than measured so the declutter
/// pass can size hundreds of candidates cheaply; a name that runs long
/// ellipsizes inside the plate.
const double _nameCharW = 8.6;
const double _nameOpenCharW = 11.8;
const double _metaCharW = 6.2;

/// Keeps a shifted plate's vertical line off the text box's rounded corner.
const double _shiftCornerInset = 6;

/// Where a plate sits: [angle] in degrees (-90 = straight up) and [distance]
/// from the ring, plus a sideways [shift] for a vertical plate slid in off
/// the screen edge.
class CalloutPlacement {
  const CalloutPlacement(this.angle, this.distance, [this.shift]);

  final double angle;
  final double distance;
  final double? shift;

  bool sameSpot(CalloutPlacement other) => angle == other.angle && distance == other.distance;

  bool samePlacement(CalloutPlacement other) =>
      sameSpot(other) && (shift ?? 0).round() == (other.shift ?? 0).round();
}

const List<double> _angles = [-90, -55, -125, -20, -160, 20, 160, 55, 125, 90];
const List<double> _distances = [78, 124, 170];

/// Tried in this order: nearest ring of spots first, straight up first.
final List<CalloutPlacement> calloutPlacements = [
  for (final d in _distances)
    for (final a in _angles) CalloutPlacement(a, d),
];
final CalloutPlacement defaultPlacement = calloutPlacements.first;

/// What a plate says. The leader line is aimed at this, not at the plate.
typedef CalloutText = ({String title, String? meta, bool open});

double calloutPlateWidth(String title, {bool open = false}) {
  final perChar = open ? _nameOpenCharW : _nameCharW;
  final text = (title.length * perChar).roundToDouble() + (platePadH + textPadH) * 2;
  return math.min(open ? plateOpenW : plateW, math.max(plateMinW, text));
}

Size _textSize(CalloutText text, double plateWidth) {
  final nameW = (text.title.length * (text.open ? _nameOpenCharW : _nameCharW)).roundToDouble();
  final metaW = text.meta == null ? 0.0 : (text.meta!.length * _metaCharW).roundToDouble();
  final width = math.min(math.max(nameW, metaW) + textPadH * 2, plateWidth - platePadH * 2);
  final height =
      (text.open ? nameOpenLineH : nameLineH) +
      (text.meta == null ? 0 : metaGap + metaLineH) +
      textPadV * 2;
  return Size(width, height);
}

/// How far a vertical plate may slide sideways and still have its straight
/// line land under the text rather than past the end of it.
double calloutMaxShift(double plateWidth, CalloutText text) =>
    math.max(0, _textSize(text, plateWidth).width / 2 - _shiftCornerInset);

Offset _plateCentre(CalloutPlacement p) {
  final radians = p.angle * math.pi / 180;
  return Offset(math.cos(radians) * p.distance + (p.shift ?? 0), math.sin(radians) * p.distance);
}

Rect _plateRect(CalloutPlacement p, double plateWidth) {
  final c = _plateCentre(p);
  return Rect.fromLTWH(c.dx - plateWidth / 2, c.dy - plateH / 2, plateWidth, plateH);
}

/// What a plate in [placement] covers, relative to its ring.
typedef CalloutFootprint = ({
  /// The whole plate: the touch target.
  Rect plate,

  /// The words themselves, padding included; the plate is transparent, so
  /// this is all anyone sees.
  Rect text,

  /// Ring to just short of the text.
  Offset lineEnd,
});

CalloutFootprint calloutFootprint(CalloutPlacement placement, double plateWidth, CalloutText text) {
  final c = _plateCentre(placement);
  final size = _textSize(text, plateWidth);
  final halfW = size.width / 2;
  final halfH = size.height / 2;

  // Land on the middle of whichever side of the text faces the ring: below
  // the name for a plate overhead, beside it for one out to the side. A
  // shifted plate keeps its line straight above (or below) the ring.
  final bySide = c.dx.abs() / halfW >= c.dy.abs() / halfH;
  final x2 = bySide ? c.dx - c.dx.sign * halfW : c.dx - (placement.shift ?? 0);
  final y2 = bySide ? c.dy : c.dy - c.dy.sign * halfH;

  return (
    plate: _plateRect(placement, plateWidth),
    text: Rect.fromCenter(center: c, width: size.width, height: size.height),
    lineEnd: Offset(x2, y2),
  );
}

/// The box a callout needs (ring touch target and plate), and where the ring
/// sits inside it.
({Size size, Offset ringAt}) calloutFrame(CalloutPlacement placement, double plateWidth) {
  final plate = _plateRect(placement, plateWidth);
  final left = math.min(-ringHitR, plate.left);
  final top = math.min(-ringHitR, plate.top);
  final right = math.max(ringHitR, plate.right);
  final bottom = math.max(ringHitR, plate.bottom);
  return (size: Size(right - left, bottom - top), ringAt: Offset(-left, -top));
}
