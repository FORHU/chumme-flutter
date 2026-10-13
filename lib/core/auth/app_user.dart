import '../api/json.dart';

/// The signed-in user, matching RN `User` in `types/api.types.ts`.
///
/// [raw] keeps the full payload, so fields not modelled yet are still stored
/// and can be read until they get a proper getter.
class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.username,
    required this.name,
    this.mobileNumber,
    this.avatarUrl,
    this.onboardingCompleted = false,
    this.artistCount,
    this.emailVerified,
    this.raw = const {},
  });

  factory AppUser.fromJson(Json json) => AppUser(
    id: json['id'] as String,
    email: json['email'] as String? ?? '',
    username: json['username'] as String? ?? '',
    name: json['name'] as String? ?? '',
    mobileNumber: json['mobileNumber'] as String?,
    avatarUrl: _avatarUrl(json),
    onboardingCompleted: json['onboardingCompleted'] as bool? ?? false,
    artistCount: (json['artistCount'] as num?)?.toInt(),
    emailVerified: json['emailVerified'] as bool?,
    raw: json,
  );

  final String id;
  final String email;
  final String username;
  final String name;
  final String? mobileNumber;
  final String? avatarUrl;
  final bool onboardingCompleted;
  final int? artistCount;
  final bool? emailVerified;
  final Json raw;

  Json toJson() => raw.isNotEmpty
      ? raw
      : {
          'id': id,
          'email': email,
          'username': username,
          'name': name,
          'mobileNumber': mobileNumber,
          'avatarUrl': avatarUrl,
          'onboardingCompleted': onboardingCompleted,
          'artistCount': artistCount,
          'emailVerified': emailVerified,
        };

  /// This user marked as onboarded. Updates [raw] too, so the flag survives
  /// [toJson] → storage → [AppUser.fromJson].
  AppUser markOnboarded() => AppUser.fromJson({...toJson(), 'onboardingCompleted': true});

  /// `avatar` is either a URL string or an object with a `url`; some older
  /// payloads send a flat `avatarUrl` instead.
  static String? _avatarUrl(Json json) {
    final avatar = json['avatar'];
    if (avatar is String && avatar.isNotEmpty) return avatar;
    if (avatar is Map && avatar['url'] is String) return avatar['url'] as String;
    return json['avatarUrl'] as String?;
  }
}
