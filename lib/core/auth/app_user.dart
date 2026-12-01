import '../api/avatar_url.dart';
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
    this.coverUrl,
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
    avatarUrl: avatarUrlFrom(json),
    coverUrl: coverUrlFrom(json),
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

  /// The wide photo behind the Profile header. See [coverPhotoField].
  final String? coverUrl;
  final bool onboardingCompleted;
  final int? artistCount;
  final bool? emailVerified;
  final Json raw;

  int get syntheticVoiceMaxSeconds =>
      const {'ADMIN', 'SUPER_ADMIN', 'DEVELOPER'}.contains(raw['role']) ? 30 : 7;

  Json toJson() => raw.isNotEmpty
      ? raw
      : {
          'id': id,
          'email': email,
          'username': username,
          'name': name,
          'mobileNumber': mobileNumber,
          'avatarUrl': avatarUrl,
          'coverPhotoUrl': coverUrl,
          'onboardingCompleted': onboardingCompleted,
          'artistCount': artistCount,
          'emailVerified': emailVerified,
        };

  /// This user marked as onboarded. Updates [raw] too, so the flag survives
  /// [toJson] → storage → [AppUser.fromJson].
  AppUser markOnboarded() => AppUser.fromJson({...toJson(), 'onboardingCompleted': true});

  /// "Kim Jiwoo", or the username for accounts without a display name.
  String get displayName => name.trim().isNotEmpty ? name.trim() : username;
}
