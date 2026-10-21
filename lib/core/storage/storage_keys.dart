/// Same key names as RN `constants/StorageKeys.ts`, so behaviour can be
/// compared side by side. (The two apps never share storage on a device.)
abstract final class StorageKeys {
  // Secure storage
  static const accessToken = 'ACCESS_TOKEN';
  static const refreshToken = 'REFRESH_TOKEN';
  static const user = 'USER';

  // Shared preferences (non-secret)
  static const notificationSettings = 'NOTIFICATION_SETTINGS';
  static const privacySettings = 'PRIVACY_SETTINGS';
  static const chatLanguage = 'CHAT_LANGUAGE';

  /// The music player's queue and place. RN's zustand `persist` name.
  static const playerSession = 'player-store';

  /// The league chip last picked on the Sports tab (RN uses this exact key,
  /// outside `constants/StorageKeys.ts`).
  static const sportsSelectedLeague = 'sports_selected_league';
}
