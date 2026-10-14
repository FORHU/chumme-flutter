import '../../../core/api/avatar_url.dart';
import '../../../core/api/json.dart';

/// What a report is about. RN `ReportTargetType`; [name] is the wire value.
enum ReportTargetType { message, user }

/// Why. RN `ReportReason`. Order is roughly most- to least-reported, with
/// [other] always last (RN `REPORT_REASONS`).
enum ReportReason {
  spam('spam'),
  harassment('harassment'),
  hate('hate'),
  nudity('nudity'),
  violence('violence'),
  selfHarm('self_harm'),
  impersonation('impersonation'),
  other('other');

  const ReportReason(this.wire);

  /// The API's value.
  final String wire;
}

/// "@lena". Tolerates usernames that already carry the @ (RN `handleOf`).
String handleOf(String? username) {
  final u = username?.trim() ?? '';
  if (u.isEmpty) return '';
  return u.startsWith('@') ? u : '@$u';
}

/// Someone who can be blocked or reported: enough to name them in a prompt.
class ModerationTarget {
  const ModerationTarget({required this.id, this.name, this.username, this.avatarUrl});

  final String id;
  final String? name;
  final String? username;
  final String? avatarUrl;

  String get handle => handleOf(username);

  /// How prompts refer to them: "@lena", else their name, else "this account".
  String get label {
    if (handle.isNotEmpty) return handle;
    final n = name?.trim() ?? '';
    return n.isNotEmpty ? n : 'this account';
  }
}

/// One row of `GET /users/me/blocks`. RN `BlockedUser`.
class BlockedUser {
  const BlockedUser({
    required this.id,
    required this.username,
    this.name,
    this.avatarUrl,
    this.blockedAt,
  });

  factory BlockedUser.fromJson(Json json) => BlockedUser(
    id: json['id']?.toString() ?? '',
    username: json['username'] as String? ?? '',
    name: json['name'] as String?,
    avatarUrl: avatarUrlFrom(json),
    blockedAt: DateTime.tryParse(json['blockedAt'] as String? ?? ''),
  );

  /// Just blocked from this device, before the list is fetched again.
  factory BlockedUser.fromTarget(ModerationTarget target) => BlockedUser(
    id: target.id,
    username: target.username ?? '',
    name: target.name,
    avatarUrl: target.avatarUrl,
    blockedAt: DateTime.now(),
  );

  final String id;
  final String username;
  final String? name;
  final String? avatarUrl;
  final DateTime? blockedAt;

  String get displayName {
    final n = name?.trim() ?? '';
    if (n.isNotEmpty) return n;
    return username.isNotEmpty ? username : 'Unknown';
  }

  ModerationTarget get target =>
      ModerationTarget(id: id, name: name, username: username, avatarUrl: avatarUrl);
}
