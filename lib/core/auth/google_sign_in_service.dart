import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../app/env.dart';
import '../logging/logger.dart';

/// What one Google Sign-In attempt came to.
sealed class GoogleSignInOutcome {
  const GoogleSignInOutcome();
}

/// The user picked an account; [idToken] is what `POST /auth/google-sso` takes.
class GoogleSignInToken extends GoogleSignInOutcome {
  const GoogleSignInToken(this.idToken);
  final String idToken;
}

/// The user backed out of the account picker. Not an error: show nothing.
class GoogleSignInCancelled extends GoogleSignInOutcome {
  const GoogleSignInCancelled();
}

/// Anything else. [message] is safe to show.
class GoogleSignInFailed extends GoogleSignInOutcome {
  const GoogleSignInFailed(this.message);
  final String message;
}

/// The native Google account picker, behind a small interface so the login
/// screen can be tested without a device. Port of RN `utils/googleAuth.ts`
/// (native path only).
abstract class GoogleSignInService {
  /// Whether the button should be shown: a web client ID is configured and
  /// this platform can run the account picker.
  bool get isAvailable;

  Future<GoogleSignInOutcome> signIn();
}

final googleSignInServiceProvider = Provider<GoogleSignInService>(
  (ref) => PluginGoogleSignInService(),
);

class PluginGoogleSignInService implements GoogleSignInService {
  Future<void>? _initialized;

  @override
  bool get isAvailable =>
      Env.googleWebClientId.isNotEmpty && GoogleSignIn.instance.supportsAuthenticate();

  /// `initialize` may only run once per process; later taps reuse the result.
  /// A failed attempt is forgotten so the next tap can retry.
  Future<void> _ensureInitialized() {
    return _initialized ??= GoogleSignIn.instance
        .initialize(
          serverClientId: Env.googleWebClientId,
          clientId: Env.googleIosClientId.isEmpty ? null : Env.googleIosClientId,
        )
        .catchError((Object e) {
          _initialized = null;
          throw e;
        });
  }

  @override
  Future<GoogleSignInOutcome> signIn() async {
    try {
      await _ensureInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        Log.warn('[google] Sign-in returned no ID token');
        return const GoogleSignInFailed('Could not get authentication token');
      }
      return GoogleSignInToken(idToken);
    } on GoogleSignInException catch (e) {
      return switch (e.code) {
        // On Android, Credential Manager also reports `canceled` when the
        // device has no Google account or the OAuth client isn't registered
        // for this package + SHA-1, so leave a trail for debugging.
        GoogleSignInExceptionCode.canceled || GoogleSignInExceptionCode.interrupted => () {
          Log.debug('[google] Sign-in ended without an account: ${e.code.name} ${e.description}');
          return const GoogleSignInCancelled();
        }(),
        GoogleSignInExceptionCode.uiUnavailable => const GoogleSignInFailed(
          'Google Sign-In is not available right now. Please try again.',
        ),
        _ => () {
          Log.error('[google] Sign-in failed (${e.code.name})', e);
          return const GoogleSignInFailed('Something went wrong signing in with Google');
        }(),
      };
    } on Object catch (e, st) {
      Log.error('[google] Sign-in failed', e, st);
      return const GoogleSignInFailed('Something went wrong signing in with Google');
    }
  }
}
