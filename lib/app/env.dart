import 'dart:io' show Platform;

/// Build-time configuration, passed with `--dart-define-from-file=env/dev.json`.
///
/// Same values the RN app reads from `EXPO_PUBLIC_*` in `.env`. Like those,
/// they are baked in when the app is built, not read at runtime: changing
/// `env/dev.json` needs a full restart (`flutter run` again), not a hot reload.
abstract final class Env {
  static const String _apiBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const String cdnUrl = String.fromEnvironment('CDN_URL');
  static const String sentryDsn = String.fromEnvironment('SENTRY_DSN');

  /// Google OAuth iOS client ID. Android needs no client ID in code: it is
  /// matched by package name + SHA-1 in the Google Cloud console.
  static const String googleIosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  /// ElevenLabs key for timing an uploaded song's lyrics (RN
  /// `EXPO_PUBLIC_ELEVENLABS_API_KEY`). Empty leaves those lyrics spread evenly
  /// over the song.
  static const String elevenLabsApiKey = String.fromEnvironment('ELEVENLABS_API_KEY');

  /// Mapbox public token (`pk.…`) for the Circles globe (RN
  /// `EXPO_PUBLIC_MAPBOX_TOKEN`). Empty shows the Circles list instead.
  static const String mapboxToken = String.fromEnvironment('MAPBOX_TOKEN');

  /// OpenWeatherMap key for the live cloud layer on the globe (RN
  /// `EXPO_PUBLIC_OWM_API_KEY`). Empty skips the clouds.
  static const String owmApiKey = String.fromEnvironment('OWM_API_KEY');

  /// KLIPY app key for GIFs and stickers in chat (partner.klipy.com). It is a
  /// client key by design: KLIPY requires searches and media loads to come
  /// from the user's device, not our server. Empty hides the GIF button.
  static const String klipyAppKey = String.fromEnvironment('KLIPY_APP_KEY');

  /// `development` or `production`; used to tag Sentry events.
  static const String appEnv = String.fromEnvironment('APP_ENV', defaultValue: 'development');

  /// Web OAuth client "Chumme Sign In" (GCP `chumme-e9468`), passed to
  /// `google_sign_in` as `serverClientId` like RN's `webClientId`. The ID token
  /// audience is this client, which the API already accepts. Empty hides the
  /// Google button rather than failing at tap time.
  static const String googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// A file under [cdnUrl], e.g. `cdnAsset('Login.mp4')`. Null when `CDN_URL`
  /// isn't set, so callers can skip the asset instead of requesting a bad URL.
  /// Tolerates [cdnUrl] with or without a trailing slash, like RN's login.
  static String? cdnAsset(String path) {
    final base = cdnUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) return null;
    return '$base/${path.replaceAll(RegExp(r'^/+'), '')}';
  }

  /// API origin without a trailing slash, mirroring RN `getApiBase()`.
  ///
  /// On Android, `localhost` / `127.0.0.1` point at the device itself, so they
  /// are rewritten to `10.0.2.2` (the host machine, seen from the emulator).
  static String get apiBaseUrl {
    final trimmed = _apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (Platform.isAndroid) {
      return trimmed.replaceAll('localhost', '10.0.2.2').replaceAll('127.0.0.1', '10.0.2.2');
    }
    return trimmed;
  }

  /// Fails fast at startup instead of letting every request hang against an
  /// empty base URL — the Flutter version of the RN "EXPO_PUBLIC_API_BASE_URL
  /// is not set" guard.
  static void assertConfigured() {
    if (_apiBaseUrl.trim().isEmpty) {
      throw StateError(
        'API_BASE_URL is not set. Run with '
        '`flutter run --dart-define-from-file=env/dev.json` '
        '(copy env/dev.example.json to env/dev.json first).',
      );
    }
  }
}
