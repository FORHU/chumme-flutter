import 'dart:async';

import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/deep_links.dart';
import '../../app/router.dart';
import '../../features/settings/data/app_version.dart';
import '../../features/settings/data/notification_settings.dart';
import '../api/api_exception.dart';
import '../auth/auth_session.dart';
import '../logging/logger.dart';
import '../permissions/notification_permission.dart';
import 'push_api.dart';
import 'push_routing.dart';

/// Android channel every push lands in. Must match the API's
/// `ANDROID_CHANNEL_ID` (chumme-api `push.service.ts`) and the
/// `default_notification_channel_id` in AndroidManifest.xml.
const pushChannelId = 'chumme_default';

const _channel = AndroidNotificationChannel(
  pushChannelId,
  'Chumme alerts',
  description: 'Replies and other activity',
  importance: Importance.high,
);

/// Starts Firebase before the first frame. Android only for now: iOS has no
/// `GoogleService-Info.plist` yet, and Firebase would throw without it.
/// Returns false, and push stays off, when it can't start.
Future<bool> initPushFirebase() async {
  if (!Platform.isAndroid) return false;
  try {
    await Firebase.initializeApp();
    _firebaseReady = true;
  } catch (e, st) {
    Log.error('[push] Firebase failed to start; push is off', e, st);
  }
  return _firebaseReady;
}

bool _firebaseReady = false;

/// Push on this device: keeps the token registered with the API while a user
/// is signed in and wants push, shows alerts that arrive while the app is
/// open, and opens the right screen when one is tapped. Watched by the app
/// root, so it runs from launch.
///
/// While the app is in the background or closed, Android shows FCM alerts by
/// itself, in [_channel].
final pushNotificationsProvider = Provider<PushNotifications>((ref) {
  final push = PushNotifications(ref);
  ref.onDispose(push.dispose);
  if (!_firebaseReady) return push;

  unawaited(push._start());
  // Registered from here, as the session can't read this provider back.
  ref.onDispose(ref.read(authSessionProvider.notifier).addBeforeSignOut(push.unregister));
  ref.listen(authSessionProvider, (_, _) => unawaited(push._sync()));
  ref.listen(notificationSettingsProvider, (_, _) => unawaited(push._sync()));
  return push;
});

class PushNotifications {
  PushNotifications(this._ref);

  /// Called only after the user asks for a kickoff reminder.
  Future<bool> prepareForReminder() async {
    if (!_firebaseReady || !_pushWanted()) return false;
    final permissions = _ref.read(notificationPermissionProvider);
    if (!await permissions.isGranted() && !await permissions.allow()) return false;
    await _sync();
    final auth = _ref.read(authSessionProvider);
    return auth is Authenticated && _registered?.userId == auth.user.id;
  }

  final Ref _ref;
  final _local = FlutterLocalNotificationsPlugin();
  final _subscriptions = <StreamSubscription<Object?>>[];

  /// The user and token the server has, so each change registers once.
  ({String userId, String token})? _registered;

  /// One [_sync] at a time; a call during one runs again after it.
  Future<void>? _syncing;
  bool _syncAgain = false;

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  Future<void> _start() async {
    try {
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
        onDidReceiveNotificationResponse: (response) => _openPayload(response.payload),
      );
      await _local
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_channel);

      _subscriptions
        ..add(FirebaseMessaging.onMessage.listen(_showWhileOpen))
        ..add(FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data)))
        // See getToken in _syncOnce for why not onRegistered.
        // ignore: deprecated_member_use
        ..add(_messaging.onTokenRefresh.listen((_) => unawaited(_sync())));

      // Tapped while the app was closed: an FCM alert, or one of ours shown
      // while it was open.
      final initial = await _messaging.getInitialMessage();
      if (initial != null) _open(initial.data);
      final launch = await _local.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _openPayload(launch!.notificationResponse?.payload);
      }
    } catch (e, st) {
      Log.error('[push] setup failed', e, st);
    }
    await _sync();
  }

  /// Registers the token while someone is signed in with push on (Settings >
  /// Notifications: the master switch and "Push notifications"), and removes
  /// it when they turn push off.
  Future<void> _sync() async {
    if (_syncing != null) {
      _syncAgain = true;
      return _syncing;
    }
    _syncing = _syncOnce();
    try {
      await _syncing;
    } finally {
      _syncing = null;
    }
    if (_syncAgain) {
      _syncAgain = false;
      await _sync();
    }
  }

  Future<void> _syncOnce() async {
    final auth = _ref.read(authSessionProvider);
    if (auth is! Authenticated) {
      // Signed out: [unregister] already ran, or the session expired, and the
      // next sign-in on this phone takes the server's row over.
      _registered = null;
      return;
    }
    try {
      if (!_pushWanted()) {
        final registered = _registered;
        if (registered != null) {
          await _ref.read(pushApiProvider).unregister(registered.token);
          _registered = null;
        }
        return;
      }

      // The FCM registration token, which the API sends to with firebase-admin.
      // Its replacement, register()/onRegistered, yields an installation ID
      // for FCM's newer direct-send, which the API doesn't use.
      // ignore: deprecated_member_use
      final token = await _messaging.getToken();
      if (token == null) return;
      if (_registered == (userId: auth.user.id, token: token)) return;
      if (kDebugMode) debugPrint('[push] FCM token: $token');

      await _ref
          .read(pushApiProvider)
          .register(token: token, platform: 'android', appVersion: await loadAppVersion());
      _registered = (userId: auth.user.id, token: token);
      Log.info('[push] Registered this device for push');
    } on ApiException catch (e) {
      Log.warn('[push] Token sync failed: ${e.message}');
    } catch (e, st) {
      Log.error('[push] Token sync failed', e, st);
    }
  }

  /// Settings that are still loading, or failed to load, count as on: they
  /// default to on, and push is how the user hears about replies.
  bool _pushWanted() {
    final settings = _ref.read(notificationSettingsProvider).value?.value;
    if (settings == null) return true;
    return settings.master && settings.isOn(channelKey(Channel.push.name));
  }

  /// Takes this device off the user's push list. Runs at sign-out, before it
  /// clears the session, since the call needs it. Gives up after a few
  /// seconds so sign-out never hangs on it.
  Future<void> unregister() async {
    final registered = _registered;
    if (registered == null) return;
    _registered = null;
    try {
      await _ref
          .read(pushApiProvider)
          .unregister(registered.token)
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      Log.warn('[push] Unregister on sign-out failed: $e');
    }
  }

  /// FCM doesn't show alerts while the app is in front, so this does, unless
  /// the user is already reading that chat.
  Future<void> _showWhileOpen(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;
    final router = _ref.read(routerProvider);
    if (isPushForOpenChat(message.data, router.routerDelegate.currentConfiguration.uri)) return;
    try {
      await _local.show(
        id: message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: notification.title,
        body: notification.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        payload: jsonEncode(message.data),
      );
    } catch (e, st) {
      Log.error('[push] Could not show an alert', e, st);
    }
  }

  void _openPayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      final data = jsonDecode(payload);
      if (data is Map<String, dynamic>) _open(data);
    } on FormatException {
      Log.warn('[push] Unreadable alert payload');
    }
  }

  void _open(Map<String, dynamic> data) {
    final location = pushLocation(data);
    if (location == null) return;
    _ref.read(deepLinksProvider).openLocation(location);
  }

  void dispose() {
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _subscriptions.clear();
  }
}
