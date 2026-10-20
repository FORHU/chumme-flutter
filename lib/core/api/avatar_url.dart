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
String? avatarUrlFrom(Json json) => _imageUrlFrom(json, 'avatar', 'avatarUrl');

/// A user payload's cover photo, read the same way as [avatarUrlFrom]:
/// [coverPhotoField] as a URL, `{ fileUrl }` or a file id, or a flat
/// `coverPhotoUrl`.
String? coverUrlFrom(Json json) => _imageUrlFrom(json, coverPhotoField, 'coverPhotoUrl');

/// The user field a cover photo is read from, and saved to once
/// [coverSavesToServer] is on: `PATCH /api/v1/users/me` would take the
/// uploaded file's id here, as `avatar` does.
///
/// A guess: the dev API refuses it today ("property coverPhoto"), having no
/// cover field at all. When the backend adds one, put its name here.
const coverPhotoField = 'coverPhoto';

/// Off while the API has no cover field: covers are kept on the phone instead
/// (`DeviceCovers`). Turn on, with [coverPhotoField] set to the real name,
/// once the backend stores them.
const coverSavesToServer = false;

String? _imageUrlFrom(Json json, String key, String flatKey) {
  final image = json[key];
  final raw = switch (image) {
    final String s => s,
    final Map<Object?, Object?> m => m['fileUrl'] ?? m['url'],
    _ => null,
  };
  return normalizeAvatarUrl(raw is String && raw.trim().isNotEmpty ? raw : json[flatKey]);
}

/// See [avatarUrlFrom].
String? normalizeAvatarUrl(Object? raw) {
  if (raw is! String) return null;
  final url = raw.trim();
  if (url.isEmpty || _uuid.hasMatch(url)) return null;
  return url.startsWith('http') ? url : 'https://$url';
}
