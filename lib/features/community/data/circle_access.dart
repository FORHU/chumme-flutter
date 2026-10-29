import '../../../core/api/json.dart';

/// Someone the owner let into their personal Circle.
class CircleGuest {
  const CircleGuest({required this.id, required this.username, this.name, this.avatarUrl});

  /// The user itself, or a grant row carrying it under `user`.
  factory CircleGuest.fromJson(Json json) {
    final user = json['user'] is Map ? json['user'] as Map : json;
    return CircleGuest(
      id: (user['id'] ?? json['userId'])?.toString() ?? '',
      username: user['username'] as String? ?? '',
      name: user['name'] as String?,
      avatarUrl: user['avatarUrl'] as String? ?? user['avatar'] as String?,
    );
  }

  final String id;
  final String username;
  final String? name;
  final String? avatarUrl;
}
