import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../app/env.dart';
import '../../../core/api/external_http.dart';
import '../globe/country_centroids.dart';

/// Why a location fix didn't come back (RN `useCurrentLocation` reasons).
enum LocateFailure { unavailable, denied, failed }

/// Either a fix or why there's none.
typedef LocateResult = ({LngLat? coords, LocateFailure? failure});

final circleLocationProvider = Provider((ref) => CircleLocation(ref.watch(externalDioProvider)));

/// Where the person is, and which country a point is in, for placing a new
/// Circle. Ports RN `hooks/useCurrentLocation.ts` and `utils/reverseGeocode.ts`.
class CircleLocation {
  CircleLocation(this._dio);

  final Dio _dio;

  /// The device's position: a recent fix if there is one (fast and enough to
  /// place a Circle), else a fresh balanced-accuracy one.
  Future<LocateResult> locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return (coords: null, failure: LocateFailure.unavailable);
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return (coords: null, failure: LocateFailure.denied);
      }
      final last = await Geolocator.getLastKnownPosition();
      final position =
          last != null && DateTime.now().difference(last.timestamp) < const Duration(minutes: 5)
          ? last
          : await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
            );
      return (coords: (lng: position.longitude, lat: position.latitude), failure: null);
    } catch (_) {
      return (coords: null, failure: LocateFailure.failed);
    }
  }

  /// The supported country at (lng, lat): Mapbox's reverse geocoder when a
  /// token is set, else (or when it fails, or lands in a country the globe
  /// can't place) the nearest supported country centre.
  Future<String> countryAt(double lng, double lat) async {
    if (Env.mapboxToken.isNotEmpty) {
      try {
        final res = await _dio.get<Object?>(
          'https://api.mapbox.com/search/geocode/v6/reverse',
          queryParameters: {
            'longitude': lng,
            'latitude': lat,
            'types': 'country',
            'limit': 1,
            'access_token': Env.mapboxToken,
          },
        );
        final code = res.statusCode == 200 ? countryCodeFromGeocode(res.data) : null;
        if (code != null && countryCentroid(code) != null) return code;
      } catch (_) {
        // Offline: the nearest centre is still a sensible answer.
      }
    }
    return nearestSupportedCountry(lng, lat);
  }
}

/// The ISO-2 code in a Mapbox v6 reverse-geocode answer, wherever this
/// response shape put it.
String? countryCodeFromGeocode(Object? body) {
  final features = body is Map ? body['features'] : null;
  final props = features is List && features.isNotEmpty && features.first is Map
      ? (features.first as Map)['properties']
      : null;
  if (props is! Map) return null;
  final context = props['context'];
  final country = context is Map ? context['country'] : null;
  final shortCode = props['short_code'];
  final raw =
      props['country_code'] ??
      (country is Map ? country['country_code'] : null) ??
      (country is Map && country['properties'] is Map
          ? (country['properties'] as Map)['country_code']
          : null) ??
      (shortCode is String ? shortCode.split('-').first : null);
  return raw is String && raw.length == 2 ? raw.toUpperCase() : null;
}
