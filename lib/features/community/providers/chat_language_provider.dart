import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/logging/logger.dart';
import '../../../core/storage/storage_keys.dart';
import '../data/chat_languages.dart';

/// Where the reader's pick is saved. Swapped for an in-memory one in tests.
abstract interface class ChatLanguageStorage {
  Future<String?> read();
  Future<void> write(String code);
}

/// `{ "language": "es" }` under [StorageKeys.chatLanguage], the same shape RN
/// saves.
class PrefsChatLanguageStorage implements ChatLanguageStorage {
  final _prefs = SharedPreferencesAsync();

  @override
  Future<String?> read() async {
    final raw = await _prefs.getString(StorageKeys.chatLanguage);
    if (raw == null) return null;
    final saved = jsonDecode(raw);
    return saved is Map ? saved['language'] as String? : null;
  }

  @override
  Future<void> write(String code) =>
      _prefs.setString(StorageKeys.chatLanguage, jsonEncode({'language': code}));
}

final chatLanguageStorageProvider = Provider<ChatLanguageStorage>(
  (ref) => PrefsChatLanguageStorage(),
);

/// The code chat messages are translated into when the reader taps
/// "Translate". RN `useChatLanguageStore`.
///
/// On-device only. Until the reader picks one, it's the device language (or
/// English when that isn't one we offer), so "Translate" works without setup.
final chatLanguageProvider = NotifierProvider<ChatLanguageController, String>(
  ChatLanguageController.new,
);

class ChatLanguageController extends Notifier<String> {
  /// Set once the reader picks; a late-loading saved value mustn't undo it.
  bool _picked = false;

  @override
  String build() {
    Future.microtask(_restore);
    return deviceChatLanguage(PlatformDispatcher.instance.locale)?.code ?? 'en';
  }

  Future<void> _restore() async {
    try {
      final saved = await ref.read(chatLanguageStorageProvider).read();
      // Older RN builds saved null for "don't translate"; those keep the default.
      if (!ref.mounted || _picked || findChatLanguage(saved) == null) return;
      state = saved!;
    } catch (e) {
      Log.warn('[ChatLanguage] Couldn’t read the saved language, using the default: $e');
    }
  }

  void set(String code) {
    if (findChatLanguage(code) == null) return;
    _picked = true;
    state = code;
    ref
        .read(chatLanguageStorageProvider)
        .write(code)
        .catchError((Object e) => Log.warn('[ChatLanguage] Couldn’t save the language: $e'));
  }
}
