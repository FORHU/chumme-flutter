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

  /// Light or dark, as chosen on the Profile tab. Flutter only; RN is dark-only.
  static const themeMode = 'THEME_MODE';

  /// The league chip last picked on the Sports tab (RN uses this exact key,
  /// outside `constants/StorageKeys.ts`).
  static const sportsSelectedLeague = 'sports_selected_league';

  /// The side picked in a fixture's match room (RN `useMatchSide`'s key).
  static String sportsSide(String eventId) => 'sports_side_$eventId';

  /// The music player's queue and place. RN's zustand `persist` name.
  static const playerSession = 'player-store';

  /// The songs the user liked. RN keeps them inside `player-store`; here
  /// they have their own key, since the player owns that one.
  static const likedSongs = 'liked-songs';

  /// The app has asked to show notifications on this device (Android 13+).
  static const notificationPermissionAsked = 'notification-permission-asked';
}
