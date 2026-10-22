import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'voice_playback.dart';
import 'voice_recording.dart';

/// The one chat bubble whose YouTube/TikTok player is open (RN
/// `useInlineVideoStore`). Opening another closes it.
final inlineVideoProvider = NotifierProvider.autoDispose<InlineVideo, String?>(InlineVideo.new);

class InlineVideo extends Notifier<String?> {
  @override
  String? build() => null;

  void play(String messageId) => state = messageId;

  /// Closes [messageId]'s player, if it's still the open one.
  void stop(String messageId) {
    if (state == messageId) state = null;
  }
}

/// Live Instagram/Facebook embeds allowed on screen at once (RN
/// `MAX_LIVE_META_PREVIEWS`). Each is a full WebView running Meta's script;
/// past this a card shows its placeholder, which opens the post in the app.
const maxLiveMetaPreviews = 3;

/// Which bubbles hold a live-embed slot (RN `useMetaInlineSlotsStore`).
final metaInlineSlotsProvider = NotifierProvider.autoDispose<MetaInlineSlots, List<String>>(
  MetaInlineSlots.new,
);

class MetaInlineSlots extends Notifier<List<String>> {
  @override
  List<String> build() => const [];

  bool acquire(String messageId) {
    if (state.contains(messageId)) return true;
    if (state.length >= maxLiveMetaPreviews) return false;
    state = [...state, messageId];
    return true;
  }

  void release(String messageId) {
    if (!state.contains(messageId)) return;
    state = [
      for (final id in state)
        if (id != messageId) id,
    ];
  }
}

/// A voice note owns the room's audio while it records or plays, so inline
/// video pauses and mutes under it (same rule as RN).
final inlineVideoSilencedProvider = Provider.autoDispose<bool>(
  (ref) =>
      ref.watch(voiceRecordingProvider.select((s) => s.isActive)) ||
      ref.watch(voicePlaybackProvider.select((s) => s.status == VoiceStatus.playing)),
);
