import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logging/logger.dart';
import '../storage/storage_keys.dart';

/// Android 13+ shows none of an app's notifications until the user allows
/// them, and only asks when the app does. Push alerts (W1-05) need this.
/// The music player's lock-screen controls are exempt, as media session
/// notifications, but anything else Chumme posts isn't.
///
/// The app asks by itself once per device: on the onboarding permissions step,
/// or on first reaching the tabs for users who onboarded before this existed.
/// After that only the user asks, from Settings > Notifications.
///
/// Off Android this does nothing and reports "allowed": iOS will ask through
/// its push setup.
abstract interface class NotificationPermission {
  /// Whether Chumme's notifications can show. Android 12 and older allow them
  /// unless the user turned them off in system settings.
  Future<bool> isGranted();

  /// Shows the system dialog, unless the app asked on this device before.
  Future<void> requestOnce();

  /// Counts as asked, so [requestOnce] won't: the user chose "Maybe later".
  Future<void> markRequested();

  /// The user asked to allow notifications: shows the system dialog, or opens
  /// Chumme's system settings when Android won't show one. Returns whether
  /// notifications are now allowed.
  Future<bool> allow();
}

class AndroidNotificationPermission implements NotificationPermission {
  final _prefs = SharedPreferencesAsync();

  @override
  Future<bool> isGranted() async => !Platform.isAndroid || await Permission.notification.isGranted;

  @override
  Future<void> requestOnce() async {
    if (!Platform.isAndroid) return;
    try {
      if (await _prefs.getBool(StorageKeys.notificationPermissionAsked) ?? false) return;
      // Before the dialog: if the app dies on it, don't ask again on relaunch.
      await _prefs.setBool(StorageKeys.notificationPermissionAsked, true);
      await Permission.notification.request();
    } catch (e, st) {
      Log.error('[permissions] notification request failed', e, st);
    }
  }

  @override
  Future<void> markRequested() async {
    if (!Platform.isAndroid) return;
    try {
      await _prefs.setBool(StorageKeys.notificationPermissionAsked, true);
    } catch (e, st) {
      Log.error('[permissions] could not save notification request', e, st);
    }
  }

  @override
  Future<bool> allow() async {
    if (!Platform.isAndroid) return true;
    // Android shows no dialog below 13, or once the user has said no twice;
    // it still opens its permission screen, invisibly, so the app can't tell
    // from pausing. The rationale flag can: it's on between a first and a
    // second no, and off on both sides of a dialog only when none showed
    // (or the user dismissed it unanswered). Then system settings is the way.
    const permission = Permission.notification;
    try {
      final secondChance = await permission.shouldShowRequestRationale;
      final status = await permission.request();
      if (status.isGranted) return true;
      if (!secondChance && !await permission.shouldShowRequestRationale) {
        await openAppSettings();
      }
      return false;
    } catch (e, st) {
      Log.error('[permissions] notification request failed', e, st);
      return false;
    }
  }
}

final notificationPermissionProvider = Provider<NotificationPermission>(
  (ref) => AndroidNotificationPermission(),
);

/// Whether Chumme's notifications can show, checked again whenever the app
/// comes back to the foreground: the user may have changed it in system
/// settings meanwhile.
final notificationsAllowedProvider = FutureProvider.autoDispose<bool>((ref) {
  final listener = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  return ref.watch(notificationPermissionProvider).isGranted();
});
