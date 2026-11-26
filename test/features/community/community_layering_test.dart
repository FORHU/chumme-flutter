import 'dart:convert';
import 'dart:ui';

import 'package:chumme/features/community/circles_view/circles_globe_style.dart';
import 'package:chumme/features/community/data/room_category.dart';
import 'package:chumme/features/community/globe/community_geo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CommunityPoint point(String id, int members) => CommunityPoint(
    category: RoomCategory(id: id, name: id, membersCount: members),
    lng: 0,
    lat: 0,
    color: const Color(0xFFC0406E),
    size: 10,
  );

  Map<String, Map<String, dynamic>> properties(
    List<CommunityPoint> points, {
    List<CommunityPoint>? visible,
  }) {
    final json = jsonDecode(
      circlesPointsGeoJson(points, (p) => p.color, rankingPoints: visible),
    ) as Map<String, dynamic>;
    return {
      for (final feature in json['features'] as List)
        feature['properties']['id'] as String: Map<String, dynamic>.from(
          feature['properties'] as Map,
        ),
    };
  }

  test('a local leader gains full glow without changing member counts', () {
    final global = point('global', 10000);
    final local = point('local', 100);
    final smaller = point('smaller', 25);
    final points = [global, local, smaller];
    final world = properties(points);
    final area = properties(points, visible: [local, smaller]);
    expect(world['local']!['localWeight'], closeTo(0.1, 1e-9));
    expect(area['local']!['localWeight'], 1);
    expect(area['local']!['tier'], 0);
    expect(area['smaller']!['localWeight'], 0.5);
    expect(area['local']!['members'], 100);
    expect(area.length, 3, reason: 'offscreen points remain available after panning');
    expect(properties(points), world, reason: 'zooming out restores global emphasis');
  });

  test('panning changes the leader and ties share emphasis', () {
    final a = point('a', 100);
    final b = point('b', 25);
    final c = point('c', 25);
    final area = properties([a, b, c], visible: [b, c]);
    expect(area['b']!['localWeight'], 1);
    expect(area['c']!['localWeight'], 1);
    expect(area['b']!['tier'], area['c']!['tier']);
  });

  test('empty and zero-member areas produce finite weights', () {
    final points = [point('zero', 0)];
    expect(properties(points)['zero']!['localWeight'], 0);
    expect(properties(points, visible: [])['zero']!['localWeight'], 0);
    expect(properties(const []), isEmpty);
  });
}
