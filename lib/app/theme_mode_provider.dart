import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/logging/logger.dart';
import '../core/storage/storage_keys.dart';

/// Where the pick is saved. Swapped for an in-memory one in tests.
abstract interface class ThemeModeStorage {
  Future<ThemeMode?> read();
  Future<void> write(ThemeMode mode);
}

/// `light` or `dark` under [StorageKeys.themeMode].
class PrefsThemeModeStorage implements ThemeModeStorage {
  final _prefs = SharedPreferencesAsync();

  @override
  Future<ThemeMode?> read() async {
    return switch (await _prefs.getString(StorageKeys.themeMode)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => null,
    };
  }

  @override
  Future<void> write(ThemeMode mode) =>
      _prefs.setString(StorageKeys.themeMode, mode == ThemeMode.light ? 'light' : 'dark');
}

final themeModeStorageProvider = Provider<ThemeModeStorage>((ref) => PrefsThemeModeStorage());

/// Light or dark. Dark until the user picks, since that's how the app has
/// always looked; the saved pick replaces it a moment after launch.
///
/// Light mode is rolled out a tab at a time, so screens not yet converted
/// still look dark-first in it.
final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

class ThemeModeController extends Notifier<ThemeMode> {
  /// Set once the user picks; a late-loading saved value mustn't undo it.
  bool _picked = false;

  @override
  ThemeMode build() {
    Future.microtask(_restore);
    return ThemeMode.dark;
  }

  Future<void> _restore() async {
    try {
      final saved = await ref.read(themeModeStorageProvider).read();
      if (!ref.mounted || _picked || saved == null) return;
      state = saved;
    } catch (e) {
      Log.warn('[ThemeMode] Couldn’t read the saved theme, using dark: $e');
    }
  }

  void set(ThemeMode mode) {
    _picked = true;
    state = mode;
    ref
        .read(themeModeStorageProvider)
        .write(mode)
        .catchError((Object e) => Log.warn('[ThemeMode] Couldn’t save the theme: $e'));
  }

  void toggle() => set(state == ThemeMode.light ? ThemeMode.dark : ThemeMode.light);
}
