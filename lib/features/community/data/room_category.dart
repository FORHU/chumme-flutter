import '../../../core/api/json.dart';
import 'circle_drafts.dart';

/// A Circle: one of the communities on the Circles tab (the globe in RN).
/// RN `RoomCategory` in `types/api.types.ts`, flattened the way
/// `getCategories` in `community.service.ts` does it.
class RoomCategory {
  const RoomCategory({
    required this.id,
    required this.name,
    this.description,
    this.membersCount = 0,
    this.imageUrl,
    this.emojiIcon,
    this.colorHex,
    this.tags = const [],
    this.targetCountries = const [],
    this.position,
    this.visibility = CircleVisibility.public,
    this.ownerId,
    this.code,
    this.hasAccess = false,
    this.membershipRequired = false,
  });

  factory RoomCategory.fromJson(Json json) {
    final design = _design(json);
    final position = design['position'] ?? json['position'];
    return RoomCategory(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      // `populationCount` is the raw field name on some responses.
      membersCount: _int(json['populationCount'] ?? json['membersCount']),
      imageUrl: _nonEmpty(json['imageUrl']),
      emojiIcon: _nonEmpty(design['emojiIcon'] ?? json['emojiIcon']),
      colorHex: _primaryColor(design['colorSet'] ?? json['colorSet']) ?? _nonEmpty(json['color']),
      tags: _strings(design['tags'] ?? json['tags']),
      targetCountries: _strings(json['targetCountries']),
      position: position is Map && position['x'] is num && position['y'] is num
          ? (lng: (position['x'] as num).toDouble(), lat: (position['y'] as num).toDouble())
          : null,
      visibility: CircleVisibility.fromApi(json['visibility']),
      ownerId: _nonEmpty(json['ownerId']?.toString()),
      code: _nonEmpty(json['keyPassword']),
      hasAccess: json['hasAccess'] == true,
      membershipRequired: json['membershipRequired'] == true,
    );
  }

  final String id;
  final String name;
  final String? description;
  final int membersCount;
  final String? imageUrl;
  final String? emojiIcon;

  final CircleVisibility visibility;
  final String? ownerId;

  /// A private Circle's code. The server sends it to the owner only.
  final String? code;

  /// The server's answer for the signed-in user: they entered a private
  /// Circle's code, or the owner of a personal one let them in.
  final bool hasAccess;
  final bool membershipRequired;

  bool isOwnedBy(String? userId) => userId != null && ownerId == userId;

  /// Whether [userId] goes straight in, without a code or an invite.
  bool canEnter(String? userId) =>
      (visibility == CircleVisibility.public && !membershipRequired) ||
      hasAccess ||
      isOwnedBy(userId);

  /// Whether [userId] sees it at all: a personal Circle hides from everyone
  /// else.
  bool isVisibleTo(String? userId) => visibility != CircleVisibility.personal || canEnter(userId);

  /// The theme colour picked at creation, as stored (`#RRGGBB`).
  final String? colorHex;
  final List<String> tags;

  /// Countries the Circle is for (ISO-2 or English name), which place it on
  /// the globe. Older Circles come back with none.
  final List<String> targetCountries;

  /// Legacy explicit globe position (`position.x` = lng, `.y` = lat); wins
  /// over [targetCountries] when set, as in RN `useCommunityGeo`.
  final ({double lng, double lat})? position;

  /// Search match on name or tag, like the RN circle search
  /// (`name` or `category`, which is the first tag).
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) || tags.any((t) => t.toLowerCase().contains(q));
  }
}

/// A room inside a Circle; opening one opens its chat. RN `RoomSubCategory`,
/// flattened like `getSubcategories`.
class RoomSubCategory {
  const RoomSubCategory({
    required this.id,
    required this.name,
    this.categoryId = '',
    this.description,
    this.membersCount = 0,
    this.imageUrl,
    this.emojiIcon,
    this.colorHex,
    this.isLive = false,
    this.activeVideoId,
  });

  factory RoomSubCategory.fromJson(Json json) {
    final design = _design(json);
    final count = json['_count'] is Map ? json['_count'] as Map : const {};
    return RoomSubCategory(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? '',
      categoryId: json['categoryId']?.toString() ?? '',
      description: json['description'] as String?,
      // getSubcategories, then SubcategoryGrid's own `_count.rooms` fallback.
      membersCount: _int(count['userChatRooms'] ?? json['membersCount'] ?? count['rooms']),
      imageUrl: _nonEmpty(json['imageUrl']),
      emojiIcon: _nonEmpty(design['emojiIcon'] ?? json['emojiIcon']),
      colorHex: _primaryColor(design['colorSet'] ?? json['colorSet']) ?? _nonEmpty(json['color']),
      isLive: json['isLive'] == true,
      activeVideoId: _nonEmpty(json['activeVideoId']),
    );
  }

  final String id;
  final String name;
  final String categoryId;
  final String? description;
  final int membersCount;
  final String? imageUrl;
  final String? emojiIcon;
  final String? colorHex;

  /// A YouTube live stream is on in this room.
  final bool isLive;
  final String? activeVideoId;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return q.isEmpty || name.toLowerCase().contains(q);
  }
}

/// `chummeVisualDesign` wins over the flat legacy fields.
Map<dynamic, dynamic> _design(Json json) {
  final design = json['chummeVisualDesign'];
  return design is Map ? design : const {};
}

/// `colorSet` is `{ primary, secondary, gradient: [] }`.
String? _primaryColor(Object? colorSet) {
  if (colorSet is! Map) return null;
  final gradient = colorSet['gradient'];
  return _nonEmpty(colorSet['primary']) ??
      (gradient is List && gradient.isNotEmpty ? _nonEmpty(gradient.first) : null);
}

int _int(Object? value) => value is num ? value.toInt() : 0;

String? _nonEmpty(Object? value) => value is String && value.isNotEmpty ? value : null;

List<String> _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];
