import 'json.dart';

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// A user payload's avatar as a loadable URL, or null for the initials
/// fallback. RN `resolveAvatarUrl` in `modules/profile/utils/avatarUrl.ts`.
///
/// `avatar` is a URL string, `{ fileUrl }` (or `{ url }`), or sometimes the
/// bare file id; older payloads send a flat `avatarUrl`. A file id isn't a
/// URL, and stored URLs can lack a scheme, so those become null and
/// `https://...` respectively.
String? avatarUrlFrom(Json json) {
  final avatar = json['avatar'];
  final raw = switch (avatar) {
    final String s => s,
    final Map<Object?, Object?> m => m['fileUrl'] ?? m['url'],
    _ => null,
  };
  return normalizeAvatarUrl(raw is String && raw.trim().isNotEmpty ? raw : json['avatarUrl']);
}

/// See [avatarUrlFrom].
String? normalizeAvatarUrl(Object? raw) {
  if (raw is! String) return null;
  final url = raw.trim();
  if (url.isEmpty || _uuid.hasMatch(url)) return null;
  return url.startsWith('http') ? url : 'https://$url';
}
