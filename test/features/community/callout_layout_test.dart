import 'dart:ui';

import 'package:chumme/features/community/data/room_category.dart';
import 'package:chumme/features/community/globe/callout_geometry.dart';
import 'package:chumme/features/community/globe/callout_layout.dart';
import 'package:chumme/features/community/globe/community_geo.dart';
import 'package:chumme/features/community/globe/globe_style.dart';
import 'package:flutter_test/flutter_test.dart';

CommunityPoint point(String id, double lng, double lat, {int members = 0, String? name}) =>
    CommunityPoint(
      category: RoomCategory(id: id, name: name ?? id, membersCount: members),
      lng: lng,
      lat: lat,
      color: const Color(0xFFFF0000),
      size: 11,
    );

const CalloutCamera manila = (lng: 121.0, lat: 14.6, zoom: 6.0, bearing: 0);
const screen = Size(400, 800);

void main() {
  group('plate geometry (RN CommunityCallout)', () {
    test('plate width is estimated from the name and clamped', () {
      expect(calloutPlateWidth('AB'), plateMinW);
      expect(calloutPlateWidth('A' * 40), plateW);
      expect(calloutPlateWidth('A' * 40, open: true), plateOpenW);
      // 10 chars × 8.6 = 86, + (10 + 6) × 2 padding.
      expect(calloutPlateWidth('ABCDEFGHIJ'), 118);
    });

    test('the default spot is straight above, and the line ends under the words', () {
      final width = calloutPlateWidth('KPOP');
      final f = calloutFootprint(defaultPlacement, width, (title: 'KPOP', meta: null, open: false));
      expect(f.plate.center.dx, closeTo(0, 1e-9));
      expect(f.plate.center.dy, closeTo(-78, 1e-9));
      expect(f.lineEnd.dx, closeTo(0, 1e-9));
      expect(f.lineEnd.dy, closeTo(f.text.bottom, 1e-9));
    });

    test('the frame holds the ring touch target and the plate', () {
      final frame = calloutFrame(defaultPlacement, 120);
      expect(frame.ringAt.dx, closeTo(60, 1e-9)); // plate is wider than the ring target
      expect(frame.ringAt.dy, 78 + plateH / 2);
      expect(frame.size.height, 78 + plateH / 2 + ringHitR);
    });
  });

  group('projection', () {
    test('the camera centre projects to the middle of the screen', () {
      final at = makeProjector(manila)(121.0, 14.6)!;
      expect(at.dx, closeTo(0, 1e-6));
      expect(at.dy, closeTo(0, 1e-6));
    });

    test('east is right and north is up', () {
      final project = makeProjector(manila);
      expect(project(122, 14.6)!.dx, greaterThan(0));
      expect(project(121, 15.6)!.dy, lessThan(0));
    });

    test('the far side of the globe is hidden', () {
      const zoomedOut = (lng: 0.0, lat: 0.0, zoom: 1.0, bearing: 0.0);
      expect(makeProjector(zoomedOut)(180, 0), isNull);
      expect(makeProjector(zoomedOut)(10, 10), isNotNull);
    });

    test('pointsInView keeps only what is on screen', () {
      final inView = pointsInView(
        [point('here', 121, 14.6), point('tokyo', 139.6, 35.6)],
        manila,
        screen,
      );
      expect(inView.map((v) => v.point.id), ['here']);
    });
  });

  test('the opening zoom draws the globe exactly as wide as asked', () {
    for (final diameter in [200.0, 342.0, 700.0]) {
      final zoom = GlobeConfig.zoomForDiameter(diameter);
      // Seen from over the equator, a point on it 30° east sits half a
      // radius right of centre (sin 30° = 0.5), so 4× that is the width.
      final project = makeProjector((lng: 0, lat: 0, zoom: zoom, bearing: 0));
      expect(project(30, 0)!.dx * 4, closeTo(diameter, 0.5));
    }
    // A phone: the whole globe fits a ~390-point-wide screen, well out from
    // RN's 1.6 (which is ~490 across).
    expect(GlobeConfig.zoomForDiameter(390 - 48), closeTo(1.07, 0.01));
  });

  group('label threshold', () {
    test('interpolates between RN stops', () {
      expect(labelMinMembers(1), 500);
      expect(labelMinMembers(5), 150);
      expect(labelMinMembers(5.5), 100);
      expect(labelMinMembers(10), 0);
    });
  });

  group('pickCallouts', () {
    test("placed plates stay on screen and don't overlap", () {
      final points = [
        for (var i = 0; i < 30; i++)
          point('c$i', 121 + (i % 6) * 0.4, 14.6 + (i ~/ 6) * 0.4, members: i),
      ];
      final placed = pickCallouts(points: points, camera: manila, size: screen);
      expect(placed, isNotEmpty);

      final project = makeProjector(manila);
      final bounds = Rect.fromCenter(
        center: Offset.zero,
        width: screen.width,
        height: screen.height,
      );
      final boxes = [
        for (final c in placed)
          calloutFootprint(c.placement, calloutPlateWidth(calloutTitle(c.point)), (
            title: calloutTitle(c.point),
            meta: null,
            open: false,
          )).text.shift(project(c.point.lng, c.point.lat)!),
      ];
      for (final b in boxes) {
        // Inclusive: words may touch the edge (Rect.contains excludes right/bottom).
        expect(bounds.inflate(1e-6).expandToInclude(b), bounds.inflate(1e-6), reason: '$b');
      }
      for (var i = 0; i < boxes.length; i++) {
        for (var j = i + 1; j < boxes.length; j++) {
          expect(
            boxes[i].overlaps(boxes[j]),
            isFalse,
            reason: '${placed[i].point.id} vs ${placed[j].point.id}',
          );
        }
      }
    });

    test('bigger Circles are placed first', () {
      final placed = pickCallouts(
        points: [point('small', 121, 14.6, members: 1), point('big', 121.2, 14.7, members: 90)],
        camera: manila,
        size: screen,
      );
      expect(placed.first.point.id, 'big');
    });

    test('the selection always gets a plate, even on top of a bigger one', () {
      final placed = pickCallouts(
        points: [point('big', 121, 14.6, members: 900), point('picked', 121, 14.6)],
        camera: manila,
        size: screen,
        selectedId: 'picked',
      );
      expect(placed.first.point.id, 'picked');
    });

    test('mid-gesture, a plate already shown keeps its spot', () {
      final kept = calloutPlacements[7];
      final placed = pickCallouts(
        points: [point('a', 121, 14.6)],
        camera: manila,
        size: screen,
        keepIds: {'a'},
        keepPlacements: {'a': kept},
        freeze: true,
      );
      expect(identical(placed.single.placement, kept), isTrue);
    });

    test('a plate near the left edge slides in rather than hanging off', () {
      // Just inside the left edge of the screen.
      final edge = point('edge', 121 - 2.1, 14.6, name: 'A VERY LONG CIRCLE NAME');
      final placed = pickCallouts(points: [edge], camera: manila, size: screen);
      expect(placed.single.placement.angle.abs(), 90);
      expect(placed.single.placement.shift, greaterThan(0));
    });
  });
}
