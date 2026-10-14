import '../../../core/api/avatar_url.dart';
import '../../../core/api/json.dart';
import '../../moderation/data/moderation_models.dart';

/// Someone else's profile, from `GET /users/:id`. The public subset of RN
/// `User`.
class PublicProfile {
  const PublicProfile({required this.id, required this.username, this.name, this.avatarUrl});

  factory PublicProfile.fromJson(Json json) => PublicProfile(
    id: json['id']?.toString() ?? '',
    username: json['username'] as String? ?? '',
    name: json['name'] as String?,
    avatarUrl: avatarUrlFrom(json),
  );

  final String id;
  final String username;
  final String? name;
  final String? avatarUrl;

  String get displayName {
    final n = name?.trim() ?? '';
    if (n.isNotEmpty) return n;
    return username.isNotEmpty ? username : 'Chumme user';
  }

  ModerationTarget get target =>
      ModerationTarget(id: id, name: name, username: username, avatarUrl: avatarUrl);
}

/// One tile of a profile's post grid. RN `Post`, cut down to what the grid
/// draws.
class ProfilePost {
  const ProfilePost({required this.id, this.thumbnailUrl, this.isVideo = false, this.caption});

  factory ProfilePost.fromJson(Json json) {
    final media = json['media'];
    final first = media is List && media.isNotEmpty && media.first is Map
        ? media.first as Map
        : const {};
    final file = first['file'];
    final thumb = first['thumbnail'] ?? (file is Map ? file['fileUrl'] : null);
    return ProfilePost(
      id: json['id']?.toString() ?? '',
      thumbnailUrl: normalizeAvatarUrl(thumb),
      isVideo: first['type'] == 'VIDEO',
      caption: json['caption'] as String?,
    );
  }

  final String id;
  final String? thumbnailUrl;
  final bool isVideo;
  final String? caption;
}

/// A page of `GET /posts?userId=`.
class PostPage {
  const PostPage({required this.posts, required this.page, required this.hasMore});

  factory PostPage.fromJson(Object? body, {required int page}) {
    final pagination = body is Map ? body['pagination'] : null;
    return PostPage(
      posts: unwrapList(body).map(ProfilePost.fromJson).toList(),
      page: page,
      hasMore: pagination is Map && pagination['hasMore'] == true,
    );
  }

  final List<ProfilePost> posts;
  final int page;
  final bool hasMore;
}
