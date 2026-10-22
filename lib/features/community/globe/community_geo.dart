import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import '../data/room_category.dart';
import '../widgets/circle_row.dart' show circleColor;
import 'country_centroids.dart';

/// A Circle placed on the globe. Port of RN `useCommunityGeo`.
class CommunityPoint {
  const CommunityPoint({
    required this.category,
    required this.lng,
    required this.lat,
    required this.color,
    required this.size,
  });

  final RoomCategory category;
  final double lng;
  final double lat;
  final Color color;

  /// Dot radius basis in px, from the member count.
  final int size;

  String get id => category.id;
}

/// Land fallbacks for Circles with no resolvable country, so none drop into
/// the ocean. Same list and order as RN, so a Circle lands in the same city on
/// both apps.
const List<LngLat> _landFallbacks = [
  (lng: 121.0, lat: 14.6), // Manila
  (lng: 120.9, lat: 14.3), // South Luzon
  (lng: 123.8, lat: 10.3), // Cebu
  (lng: 125.6, lat: 7.1), // Davao
  (lng: 139.6, lat: 35.6), // Tokyo
  (lng: 135.5, lat: 34.6), // Osaka
  (lng: 126.9, lat: 37.5), // Seoul
  (lng: 129.0, lat: 35.1), // Busan
  (lng: 100.5, lat: 13.7), // Bangkok
  (lng: 106.8, lat: -6.2), // Jakarta
  (lng: 103.8, lat: 1.35), // Singapore
  (lng: 101.6, lat: 3.1), // Kuala Lumpur
  (lng: 77.2, lat: 28.6), // New Delhi
  (lng: 72.8, lat: 19.0), // Mumbai
  (lng: 116.4, lat: 39.9), // Beijing
  (lng: 121.4, lat: 31.2), // Shanghai
  (lng: 114.1, lat: 22.3), // Hong Kong
  (lng: 151.2, lat: -33.8), // Sydney
  (lng: 144.9, lat: -37.8), // Melbourne
  (lng: -74.0, lat: 40.7), // New York
  (lng: -118.2, lat: 34.0), // Los Angeles
  (lng: -87.6, lat: 41.8), // Chicago
  (lng: -95.3, lat: 29.7), // Houston
  (lng: -79.3, lat: 43.6), // Toronto
  (lng: -123.1, lat: 49.2), // Vancouver
  (lng: -99.1, lat: 19.4), // Mexico City
  (lng: -46.6, lat: -23.5), // Sao Paulo
  (lng: -43.1, lat: -22.9), // Rio de Janeiro
  (lng: -58.3, lat: -34.6), // Buenos Aires
  (lng: -70.6, lat: -33.4), // Santiago
  (lng: -74.0, lat: 4.7), // Bogota
  (lng: 2.3, lat: 48.8), // Paris
  (lng: 13.4, lat: 52.5), // Berlin
  (lng: -0.1, lat: 51.5), // London
  (lng: 12.4, lat: 41.9), // Rome
  (lng: -3.7, lat: 40.4), // Madrid
  (lng: 4.9, lat: 52.3), // Amsterdam
  (lng: 37.6, lat: 55.7), // Moscow
  (lng: 31.2, lat: 30.0), // Cairo
  (lng: 3.3, lat: 6.5), // Lagos
  (lng: 36.8, lat: -1.2), // Nairobi
  (lng: 28.0, lat: -26.2), // Johannesburg
  (lng: 46.6, lat: 24.7), // Riyadh
  (lng: 55.2, lat: 25.2), // Dubai
];

/// FNV-1a, matching RN's `hashString` bit for bit (`Math.imul` + `>>> 0`).
int _hash(String input) {
  var h = 2166136261;
  for (final unit in input.codeUnits) {
    h ^= unit;
    h = (h * 16777619) & 0xFFFFFFFF;
  }
  return h;
}

/// Explicit position first, then a golden-angle spiral around the first
/// resolvable country, then a stable land fallback picked by id hash.
List<CommunityPoint> placeCommunities(List<RoomCategory> categories) {
  final perCountry = <String, int>{};
  final points = <CommunityPoint>[];

  for (var index = 0; index < categories.length; index++) {
    final cat = categories[index];
    double lng;
    double lat;

    final country = cat.targetCountries.where((c) => countryCentroid(c) != null).firstOrNull;
    if (cat.position case final p?) {
      lng = p.lng;
      lat = p.lat;
    } else if (country != null) {
      final centroid = countryCentroid(country)!;
      final n = perCountry[country] = (perCountry[country] ?? 0) + 1;
      final angle = n * 2.399963; // golden angle, radians
      final dist = 0.5 * math.sqrt(n);
      lng = centroid.lng + math.cos(angle) * dist;
      lat = centroid.lat + math.sin(angle) * dist * 0.8;
    } else {
      final h = _hash(cat.id);
      final base = _landFallbacks[h % _landFallbacks.length];
      final offset = ((h >> 8) % 100) / 200 - 0.25;
      lng = base.lng + offset;
      lat = base.lat + offset * 0.7;
    }

    points.add(
      CommunityPoint(
        category: cat,
        lng: lng,
        lat: lat,
        color: circleColor(cat, index),
        size: (11 + math.min(16, math.sqrt(cat.membersCount) * 2.2)).round(),
      ),
    );
  }
  return points;
}

/// `#RRGGBB`, for data-driven `['get', 'color']` in the style.
String cssHex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Clustered dots source: id for taps, name for labels, colour and size.
String pointsGeoJson(Iterable<CommunityPoint> points) => _collection(
  points.map(
    (p) => _feature(p, {
      'id': p.id,
      'name': p.category.name,
      'membersCount': p.category.membersCount,
      'color': cssHex(p.color),
      'size': p.size,
    }),
  ),
);

/// Heatmap source: weight only.
String heatGeoJson(Iterable<CommunityPoint> points) =>
    _collection(points.map((p) => _feature(p, {'membersCount': p.category.membersCount})));

/// One Circle alone (or none), for the selection and focus rings.
String pointGeoJson(CommunityPoint? p) => _collection(
  p == null
      ? const []
      : [
          _feature(p, {'color': cssHex(p.color), 'size': p.size}),
        ],
);

Map<String, Object?> _feature(CommunityPoint p, Map<String, Object?> properties) => {
  'type': 'Feature',
  'geometry': {
    'type': 'Point',
    'coordinates': [p.lng, p.lat],
  },
  'properties': properties,
};

String _collection(Iterable<Map<String, Object?>> features) =>
    jsonEncode({'type': 'FeatureCollection', 'features': features.toList()});
