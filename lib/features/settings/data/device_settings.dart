import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/logging/logger.dart';

/// Settings saved on this device as one JSON blob. Privacy and notification
/// preferences both work this way, as in RN: chumme-api has no endpoint for
/// either yet, and the published Privacy Policy says they stay on the device.
abstract interface class SettingsStore {
  Future<Map<String, dynamic>?> read(String key);
  Future<void> write(String key, Map<String, dynamic> value);
}

class PrefsSettingsStore implements SettingsStore {
  final _prefs = SharedPreferencesAsync();

  @override
  Future<Map<String, dynamic>?> read(String key) async {
    final raw = await _prefs.getString(key);
    if (raw == null) return null;
    final value = jsonDecode(raw);
    return value is Map<String, dynamic> ? value : null;
  }

  @override
  Future<void> write(String key, Map<String, dynamic> value) =>
      _prefs.setString(key, jsonEncode(value));
}

final settingsStoreProvider = Provider<SettingsStore>((ref) => PrefsSettingsStore());

/// The settings, and whether the newest change failed to save.
class Saved<T> {
  const Saved(this.value, {this.saveFailed = false});

  final T value;

  /// What's on screen isn't stored; offer a retry.
  final bool saveFailed;
}

/// Loads once, applies changes instantly, and writes each one through.
///
/// A failed load is an error state, not defaults: editing defaults would
/// overwrite what the user actually saved (RN `loadError`). Each write carries
/// the whole blob, so only the newest one decides whether the screen is saved.
abstract class DeviceSettingsController<T> extends AsyncNotifier<Saved<T>> {
  String get storageKey;
  T fromJson(Map<String, dynamic>? json);
  Map<String, dynamic> toJson(T value);

  SettingsStore get _store => ref.read(settingsStoreProvider);
  int _latestSave = 0;

  @override
  Future<Saved<T>> build() async => Saved(fromJson(await _store.read(storageKey)));

  /// Applies [edit] and saves the result. Ignored until loaded.
  void change(T Function(T current) edit) {
    final current = state.value;
    if (current == null) return;
    final next = edit(current.value);
    state = AsyncData(Saved(next, saveFailed: current.saveFailed));
    _persist(next);
  }

  /// Writes what's on screen again after a failed save.
  void retrySave() {
    final current = state.value;
    if (current != null) _persist(current.value);
  }

  Future<void> _persist(T value) async {
    final seq = ++_latestSave;
    var failed = false;
    try {
      await _store.write(storageKey, toJson(value));
    } catch (e) {
      Log.warn('[settings] Failed to save $storageKey: $e');
      failed = true;
    }
    if (!ref.mounted || seq != _latestSave) return;
    final shown = state.value;
    if (shown != null && shown.saveFailed != failed) {
      state = AsyncData(Saved(shown.value, saveFailed: failed));
    }
  }
}
