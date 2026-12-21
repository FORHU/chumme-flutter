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

/// How much of a video must be on screen before it autoplays.
const autoplayVisibleFraction = 0.6;

/// The one video, uploaded or linked, that autoplays (with sound): the most
/// visible of those at least [autoplayVisibleFraction] on screen. Null when none
/// is.
final videoAutoplayProvider = NotifierProvider.autoDispose<VideoAutoplay, String?>(
  VideoAutoplay.new,
);

class VideoAutoplay extends Notifier<String?> {
  /// By message and the widget showing it: a post's own page opens over the
  /// feed that still holds the same post.
  final _visible = <(String, Object?), double>{};

  @override
  String? build() => null;

  /// [messageId]'s video, as shown by [source], is now [fraction] (0..1) on
  /// screen.
  void report(String messageId, double fraction, {Object? source}) {
    if (fraction >= autoplayVisibleFraction) {
      _visible[(messageId, source)] = fraction;
    } else {
      _visible.remove((messageId, source));
    }
    String? best;
    var bestFraction = 0.0;
    for (final MapEntry(key: (id, _), value: f) in _visible.entries) {
      // Ties keep the current one, so two fully visible clips don't swap.
      if (f > bestFraction || (f == bestFraction && id == state)) {
        best = id;
        bestFraction = f;
      }
    }
    if (best != state) state = best;
  }
}

/// Live embeds allowed on screen at once (RN `MAX_LIVE_META_PREVIEWS`):
/// Instagram/Facebook posts and TikTok players resting on their first frame.
/// Each is a full WebView; past this a card shows its placeholder instead.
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
