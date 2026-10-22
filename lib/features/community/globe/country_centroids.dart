/// Country → (lng, lat) centroid for placing Circles on the globe. Port of RN
/// `modules/community/utils/countryCentroids.ts`.
///
/// Accepts ISO-3166 alpha-2 codes ("PH") or common English names
/// ("Philippines"): `ChummeCategory.targetCountries` is free-form in the DB.
library;

import 'dart:math' as math;

typedef LngLat = ({double lng, double lat});

const Map<String, LngLat> _centroids = {
  'AR': (lng: -63.6, lat: -34.6),
  'AU': (lng: 134.5, lat: -25.7),
  'AT': (lng: 14.1, lat: 47.6),
  'BD': (lng: 90.4, lat: 23.7),
  'BE': (lng: 4.6, lat: 50.6),
  'BR': (lng: -53.1, lat: -10.8),
  'CA': (lng: -98.3, lat: 56.1),
  'CH': (lng: 8.2, lat: 46.8),
  'CL': (lng: -71.4, lat: -35.7),
  'CN': (lng: 103.8, lat: 36.6),
  'CO': (lng: -73.1, lat: 3.9),
  'CZ': (lng: 15.3, lat: 49.8),
  'DE': (lng: 10.4, lat: 51.1),
  'DK': (lng: 10.0, lat: 55.9),
  'EG': (lng: 29.9, lat: 26.5),
  'ES': (lng: -3.6, lat: 40.2),
  'FI': (lng: 26.3, lat: 64.5),
  'FR': (lng: 2.2, lat: 46.6),
  'GB': (lng: -2.9, lat: 54.2),
  'GH': (lng: -1.2, lat: 7.9),
  'GR': (lng: 22.9, lat: 39.1),
  'HK': (lng: 114.1, lat: 22.4),
  'ID': (lng: 117.3, lat: -2.2),
  'IE': (lng: -8.1, lat: 53.2),
  'IL': (lng: 35.0, lat: 31.5),
  'IN': (lng: 79.6, lat: 22.9),
  'IT': (lng: 12.1, lat: 42.8),
  'JP': (lng: 138.0, lat: 36.5),
  'KE': (lng: 37.8, lat: 0.5),
  'KH': (lng: 104.9, lat: 12.7),
  'KR': (lng: 127.8, lat: 36.4),
  'LA': (lng: 103.8, lat: 18.5),
  'MA': (lng: -6.3, lat: 31.9),
  'MX': (lng: -102.5, lat: 23.9),
  'MY': (lng: 109.7, lat: 3.8),
  'NG': (lng: 8.1, lat: 9.6),
  'NL': (lng: 5.3, lat: 52.1),
  'NO': (lng: 15.3, lat: 68.8),
  'NP': (lng: 83.9, lat: 28.2),
  'NZ': (lng: 171.5, lat: -41.8),
  'PE': (lng: -74.4, lat: -9.2),
  'PH': (lng: 122.9, lat: 11.8),
  'PK': (lng: 69.4, lat: 29.9),
  'PL': (lng: 19.4, lat: 52.1),
  'PT': (lng: -8.5, lat: 39.6),
  'RO': (lng: 25.0, lat: 45.8),
  'RU': (lng: 96.7, lat: 61.5),
  'SA': (lng: 44.5, lat: 24.0),
  'SE': (lng: 16.7, lat: 62.8),
  'SG': (lng: 103.8, lat: 1.35),
  'TH': (lng: 101.0, lat: 15.1),
  'TR': (lng: 35.2, lat: 39.1),
  'TW': (lng: 120.9, lat: 23.7),
  'UA': (lng: 31.4, lat: 49.0),
  'US': (lng: -98.6, lat: 39.8),
  'VN': (lng: 106.3, lat: 16.6),
  'ZA': (lng: 25.1, lat: -29.0),
};

/// Lowercase common name → ISO-2.
const Map<String, String> _nameToCode = {
  'argentina': 'AR',
  'australia': 'AU',
  'austria': 'AT',
  'bangladesh': 'BD',
  'belgium': 'BE',
  'brazil': 'BR',
  'cambodia': 'KH',
  'canada': 'CA',
  'chile': 'CL',
  'china': 'CN',
  'colombia': 'CO',
  'czech republic': 'CZ',
  'denmark': 'DK',
  'egypt': 'EG',
  'finland': 'FI',
  'france': 'FR',
  'germany': 'DE',
  'ghana': 'GH',
  'greece': 'GR',
  'hong kong': 'HK',
  'india': 'IN',
  'indonesia': 'ID',
  'ireland': 'IE',
  'israel': 'IL',
  'italy': 'IT',
  'japan': 'JP',
  'kenya': 'KE',
  'laos': 'LA',
  'malaysia': 'MY',
  'mexico': 'MX',
  'morocco': 'MA',
  'nepal': 'NP',
  'netherlands': 'NL',
  'new zealand': 'NZ',
  'nigeria': 'NG',
  'norway': 'NO',
  'pakistan': 'PK',
  'peru': 'PE',
  'philippines': 'PH',
  'poland': 'PL',
  'portugal': 'PT',
  'romania': 'RO',
  'russia': 'RU',
  'saudi arabia': 'SA',
  'singapore': 'SG',
  'south africa': 'ZA',
  'south korea': 'KR',
  'korea': 'KR',
  'spain': 'ES',
  'sweden': 'SE',
  'switzerland': 'CH',
  'taiwan': 'TW',
  'thailand': 'TH',
  'turkey': 'TR',
  'ukraine': 'UA',
  'united kingdom': 'GB',
  'uk': 'GB',
  'united states': 'US',
  'usa': 'US',
  'united states of america': 'US',
  'vietnam': 'VN',
};

/// Countries the create-Circle form can offer: exactly the ones the globe can
/// place, so a picked country never scatters a Circle to a random spot. Names
/// are the first alias per code ("United Kingdom" before "Uk"), A to Z.
final List<({String code, String name})> supportedCountries = () {
  final names = <String, String>{};
  for (final MapEntry(key: name, value: code) in _nameToCode.entries) {
    names.putIfAbsent(code, () => name);
  }
  String title(String s) => s.replaceAllMapped(RegExp(r'\b[a-z]'), (m) => m[0]!.toUpperCase());
  return [for (final code in _centroids.keys) (code: code, name: title(names[code] ?? code))]
    ..sort((a, b) => a.name.compareTo(b.name));
}();

/// The supported country whose centre is closest to (lng, lat): RN's fallback
/// when reverse geocoding fails or lands somewhere the globe can't place.
String nearestSupportedCountry(double lng, double lat) {
  var best = _centroids.keys.first;
  var bestDistance = double.infinity;
  final cosLat = math.cos(lat * math.pi / 180);
  for (final MapEntry(key: code, value: c) in _centroids.entries) {
    final dLng = (c.lng - lng) * cosLat;
    final dLat = c.lat - lat;
    final distance = dLng * dLng + dLat * dLat;
    if (distance < bestDistance) {
      bestDistance = distance;
      best = code;
    }
  }
  return best;
}

/// A country code or name → its centroid, or null if unknown.
LngLat? countryCentroid(String country) {
  final trimmed = country.trim();
  if (trimmed.isEmpty) return null;
  final asCode = _centroids[trimmed.toUpperCase()];
  if (asCode != null) return asCode;
  final code = _nameToCode[trimmed.toLowerCase()];
  return code == null ? null : _centroids[code];
}
