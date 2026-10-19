import 'package:chumme/features/community/data/room_category.dart';
import 'package:chumme/features/community/globe/community_geo.dart';
import 'package:flutter_test/flutter_test.dart';

/// Expected values come from running RN `useCommunityGeo` on the same input,
/// so a Circle sits in the same spot on both apps.
void main() {
  RoomCategory cat(String id, {List<String> countries = const [], int members = 0}) =>
      RoomCategory(id: id, name: id, targetCountries: countries, membersCount: members);

  test('unplaced Circles land on the same fallback city as RN', () {
    final points = placeCommunities([
      cat('cm9x2k1ab0000'),
      cat('a1b2c3d4-e5f6-7890-abcd-ef1234567890'),
    ]);
    expect(points[0].lng, closeTo(72.81, 1e-9)); // Mumbai
    expect(points[0].lat, closeTo(19.007, 1e-9));
    expect(points[1].lng, closeTo(121.395, 1e-9)); // Shanghai
    expect(points[1].lat, closeTo(31.1965, 1e-9));
  });

  test('Circles in one country spiral out from its centroid', () {
    final points = placeCommunities([
      cat('a', countries: ['PH']),
      cat('b', countries: ['Atlantis', 'PH']),
    ]);
    expect(points[0].lng, closeTo(122.5313156385506, 1e-9));
    expect(points[0].lat, closeTo(12.070196185462507, 1e-9));
    expect(points[1].lng, closeTo(122.96181899915611, 1e-9));
    expect(points[1].lat, closeTo(11.236480538703644, 1e-9));
  });

  test('a country name resolves, but counts apart from its code (as in RN)', () {
    final points = placeCommunities([
      cat('a', countries: ['PH']),
      cat('b', countries: ['philippines']),
    ]);
    // RN keys the spiral by the raw string, so both are the first in theirs.
    expect((points[1].lng, points[1].lat), (points[0].lng, points[0].lat));
  });

  test('explicit position wins, and size grows with members', () {
    final points = placeCommunities([
      RoomCategory(
        id: 'p',
        name: 'p',
        targetCountries: const ['PH'],
        position: (lng: 10, lat: 20),
        membersCount: 100,
      ),
    ]);
    expect((points[0].lng, points[0].lat), (10, 20));
    expect(points[0].size, 27); // 11 + min(16, sqrt(100) * 2.2)
  });
}
