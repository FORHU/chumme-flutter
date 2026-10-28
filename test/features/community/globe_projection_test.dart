import 'dart:ui';

import 'package:chumme/features/community/data/room_category.dart';
import 'package:chumme/features/community/globe/community_geo.dart';
import 'package:chumme/features/community/globe/globe_projection.dart';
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

const GlobeCamera manila = (lng: 121.0, lat: 14.6, zoom: 6.0, bearing: 0);
const screen = Size(400, 800);

void main() {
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
}
