import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../api/api_exception.dart';
import '../api/json.dart';
import '../logging/logger.dart';
import '../socket/socket_service.dart';
import '../storage/token_storage.dart';
import 'app_user.dart';
import 'auth_api.dart';

/// Where the app is in the sign-in lifecycle. The router guard reads this.
sealed class AuthState {
  const AuthState();
}

/// Still reading the stored session at startup — show the splash.
class AuthUnknown extends AuthState {
  const AuthUnknown();
}

class Unauthenticated extends AuthState {
  const Unauthenticated();
}

class Authenticated extends AuthState {
  const Authenticated(this.user);
  final AppUser user;
}

final authSessionProvider = NotifierProvider<AuthSession, AuthState>(AuthSession.new);

/// Convenience: the signed-in user, or null.
final currentUserProvider = Provider<AppUser?>((ref) {
  final state = ref.watch(authSessionProvider);
  return state is Authenticated ? state.user : null;
});

/// Owns the session: restore on startup, sign in, sign out, force-logout.
/// The Flutter side of RN `stores/useAuthStore.ts`.
class AuthSession extends Notifier<AuthState> {
  TokenStorage get _storage => ref.read(tokenStorageProvider);
  AuthApi get _api => ref.read(authApiProvider);

  final _beforeSignOut = <Future<void> Function()>{};

  /// Runs [task] at the start of every [signOut], while the session still
  /// works. Returns a callback that removes it.
  ///
  /// For services that listen to this provider, such as push: reading one of
  /// those from here is a circular dependency, which Riverpod throws on in
  /// debug builds.
  void Function() addBeforeSignOut(Future<void> Function() task) {
    _beforeSignOut.add(task);
    return () => _beforeSignOut.remove(task);
  }

  @override
  AuthState build() {
    Future.microtask(_restore);
    return const AuthUnknown();
  }

  Future<void> _restore() async {
    final token = await _storage.readAccessToken();
    final storedUser = await _storage.readUser();
    if (token == null || storedUser == null) {
      state = const Unauthenticated();
      return;
    }
    try {
      _setUser(AppUser.fromJson(storedUser));
    } catch (e, st) {
      Log.error('[auth] Stored user is unreadable, signing out', e, st);
      await _storage.clear();
      state = const Unauthenticated();
      return;
    }
    // Refresh the cached user in the background. A 401 here is handled by
    // the interceptor (refresh or force-logout); other errors keep the cache.
    await refreshUser();
  }

  /// Persists a successful login / SSO / signup and switches to [Authenticated].
  Future<void> signIn(AuthTokens tokens) async {
    await _storage.writeAccessToken(tokens.accessToken);
    if (tokens.refreshToken != null) await _storage.writeRefreshToken(tokens.refreshToken!);

    // SSO responses can omit the user; fetch it with the new token.
    final user = tokens.user ?? await _api.me();
    await _storage.writeUser(user.toJson());
    _setUser(user);
  }

  /// Re-fetches `/users/me`. Silent on network errors.
  Future<void> refreshUser() async {
    try {
      final user = await _api.me();
      if (state is! Authenticated) return; // signed out meanwhile
      await _storage.writeUser(user.toJson());
      _setUser(user);
    } on ApiException catch (e) {
      Log.warn('[auth] refreshUser failed: ${e.message}');
    }
  }

  /// Shows a profile edit the server has accepted. RN `updateUser` in
  /// `stores/useAuthStore.ts`.
  ///
  /// Re-reads the user, since `avatar` goes up as a file id and only comes
  /// back as `{ id, fileUrl }` from `/users/me`, then lays [changes] on top so
  /// a stale read can't undo what was just saved. If the read fails,
  /// [changes] go over the cached user instead; pass `avatar` as
  /// `{ id, fileUrl }` so the new photo shows either way.
  Future<void> applyProfileChanges(Json changes) async {
    if (state is! Authenticated) return;
    Json fresh = const {};
    try {
      fresh = (await _api.me()).toJson();
    } on ApiException catch (e) {
      Log.warn('[auth] refresh after profile update failed, using the saved fields: ${e.message}');
    }
    final current = state;
    if (current is! Authenticated) return; // signed out meanwhile
    final user = AppUser.fromJson({...current.user.toJson(), ...fresh, ...changes});
    await _storage.writeUser(user.toJson());
    _setUser(user);
  }

  /// Ends onboarding after the mic-permission step (RN `finalizeOnboarding`).
  ///
  /// Marks the user onboarded locally first, so the router lets them into the
  /// app even if the OS permission dialog or the network gets in the way; then
  /// tells the server (best effort) and refreshes the user, keeping the flag.
  Future<void> finalizeOnboarding() async {
    final current = state;
    if (current is! Authenticated) return;
    final onboarded = current.user.markOnboarded();
    await _storage.writeUser(onboarded.toJson());
    _setUser(onboarded);

    try {
      await _api.completeOnboarding();
    } on ApiException catch (e) {
      Log.warn('[auth] completeOnboarding failed, keeping local completion: ${e.message}');
    }

    try {
      final fresh = (await _api.me()).markOnboarded();
      if (state is! Authenticated) return;
      await _storage.writeUser(fresh.toJson());
      _setUser(fresh);
    } on ApiException catch (e) {
      Log.warn('[auth] refresh after onboarding failed: ${e.message}');
    }
  }

  /// How long [signOut] waits for the server before signing out anyway.
  static const _logoutTimeout = Duration(seconds: 5);

  /// User-initiated logout: run the [addBeforeSignOut] tasks and revoke the
  /// refresh token (both best effort), then clear. Nothing that goes wrong
  /// with the first two may keep the user signed in.
  Future<void> signOut() async {
    try {
      for (final task in _beforeSignOut.toList()) {
        try {
          await task();
        } catch (e, st) {
          Log.error('[auth] A before-sign-out task failed', e, st);
        }
      }
      final refreshToken = await _storage.readRefreshToken();
      if (refreshToken != null) await _api.logout(refreshToken).timeout(_logoutTimeout);
    } on ApiException catch (e) {
      Log.warn('[auth] Backend logout failed: ${e.message}');
    } on TimeoutException {
      Log.warn('[auth] Backend logout timed out');
    } catch (e, st) {
      Log.error('[auth] Backend logout failed', e, st);
    } finally {
      await _storage.clear();
      _clearSessionSideEffects();
      state = const Unauthenticated();
    }
  }

  /// Called by the API interceptor (and later by the socket client)
  /// when both tokens are dead. Storage is already cleared by the caller.
  void onForcedLogout() {
    if (state is Unauthenticated) return;
    Log.info('[auth] Force logout triggered by expired tokens.');
    _clearSessionSideEffects();
    state = const Unauthenticated();
  }

  void _clearSessionSideEffects() {
    ref.read(socketServiceProvider).disconnect();
    Sentry.configureScope((scope) => scope.setUser(null));
  }

  void _setUser(AppUser user) {
    Sentry.configureScope(
      (scope) => scope.setUser(SentryUser(id: user.id, username: user.username)),
    );
    state = Authenticated(user);
  }
}
