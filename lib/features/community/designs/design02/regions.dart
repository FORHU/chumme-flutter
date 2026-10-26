import '../../globe/community_geo.dart';
import '../../globe/country_centroids.dart';
import '../design01/design01_palette.dart';

/// World regions for Design 02's "Top regions" row, each with where the
/// globe flies to show it.
enum WorldRegion {
  eastAsia('East Asia', lng: 125, lat: 35, zoom: 2.6),
  seAsia('SE Asia', lng: 112, lat: 8, zoom: 2.8),
  southAsia('South Asia', lng: 78, lat: 22, zoom: 2.8),
  middleEast('Middle East', lng: 42, lat: 27, zoom: 2.8),
  europe('Europe', lng: 12, lat: 50, zoom: 2.6),
  africa('Africa', lng: 18, lat: 3, zoom: 2.2),
  northAmerica('North America', lng: -98, lat: 42, zoom: 2.2),
  latinAmerica('Latin America', lng: -62, lat: -12, zoom: 2.2),
  oceania('Oceania', lng: 145, lat: -28, zoom: 2.4);

  const WorldRegion(this.label, {required this.lng, required this.lat, required this.zoom});

  final String label;
  final double lng;
  final double lat;
  final double zoom;
}

/// Every country the globe can place, by region.
const Map<String, WorldRegion> _regionOf = {
  'CN': WorldRegion.eastAsia,
  'HK': WorldRegion.eastAsia,
  'JP': WorldRegion.eastAsia,
  'KR': WorldRegion.eastAsia,
  'TW': WorldRegion.eastAsia,
  'ID': WorldRegion.seAsia,
  'KH': WorldRegion.seAsia,
  'LA': WorldRegion.seAsia,
  'MY': WorldRegion.seAsia,
  'PH': WorldRegion.seAsia,
  'SG': WorldRegion.seAsia,
  'TH': WorldRegion.seAsia,
  'VN': WorldRegion.seAsia,
  'BD': WorldRegion.southAsia,
  'IN': WorldRegion.southAsia,
  'NP': WorldRegion.southAsia,
  'PK': WorldRegion.southAsia,
  'IL': WorldRegion.middleEast,
  'SA': WorldRegion.middleEast,
  'TR': WorldRegion.middleEast,
  'AT': WorldRegion.europe,
  'BE': WorldRegion.europe,
  'CH': WorldRegion.europe,
  'CZ': WorldRegion.europe,
  'DE': WorldRegion.europe,
  'DK': WorldRegion.europe,
  'ES': WorldRegion.europe,
  'FI': WorldRegion.europe,
  'FR': WorldRegion.europe,
  'GB': WorldRegion.europe,
  'GR': WorldRegion.europe,
  'IE': WorldRegion.europe,
  'IT': WorldRegion.europe,
  'NL': WorldRegion.europe,
  'NO': WorldRegion.europe,
  'PL': WorldRegion.europe,
  'PT': WorldRegion.europe,
  'RO': WorldRegion.europe,
  'RU': WorldRegion.europe,
  'SE': WorldRegion.europe,
  'UA': WorldRegion.europe,
  'EG': WorldRegion.africa,
  'GH': WorldRegion.africa,
  'KE': WorldRegion.africa,
  'MA': WorldRegion.africa,
  'NG': WorldRegion.africa,
  'ZA': WorldRegion.africa,
  'CA': WorldRegion.northAmerica,
  'US': WorldRegion.northAmerica,
  'AR': WorldRegion.latinAmerica,
  'BR': WorldRegion.latinAmerica,
  'CL': WorldRegion.latinAmerica,
  'CO': WorldRegion.latinAmerica,
  'MX': WorldRegion.latinAmerica,
  'PE': WorldRegion.latinAmerica,
  'AU': WorldRegion.oceania,
  'NZ': WorldRegion.oceania,
};

/// One region's Circles, totalled.
class RegionSummary {
  const RegionSummary({
    required this.region,
    required this.points,
    required this.members,
    this.topTag,
  });

  final WorldRegion region;
  final List<CommunityPoint> points;
  final int members;

  /// The tag most of its Circles share, for "Mostly K-pop".
  final String? topTag;
}

/// The regions with Circles in them, most members first.
List<RegionSummary> summariseRegions(List<CommunityPoint> points) {
  final byRegion = <WorldRegion, List<CommunityPoint>>{};
  for (final p in points) {
    final region = _regionOf[nearestSupportedCountry(p.lng, p.lat)];
    if (region != null) (byRegion[region] ??= []).add(p);
  }
  return [
    for (final MapEntry(key: region, value: inRegion) in byRegion.entries)
      RegionSummary(
        region: region,
        points: inRegion,
        members: inRegion.fold(0, (sum, p) => sum + p.category.membersCount),
        topTag: topTags([for (final p in inRegion) p.category], max: 1).firstOrNull,
      ),
  ]..sort((a, b) => b.members.compareTo(a.members));
}

/// [summary]'s part of all the members across [regions], 0–1.
double regionShare(List<RegionSummary> regions, RegionSummary summary) {
  final total = regions.fold(0, (sum, r) => sum + r.members);
  return total == 0 ? 0 : summary.members / total;
}
