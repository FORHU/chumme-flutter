import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../providers/voice_playback.dart';
import '../providers/voice_recording.dart';

/// The mic in a Circle composer: tap to record, tap again to stop and send.
/// Shared by the room's box and a post's comment box.
///
/// While a take runs the composer must keep this on screen and its text box
/// read-only, or the take is left with no way to stop it.
class VoiceNoteButton extends ConsumerWidget {
  const VoiceNoteButton({
    super.key,
    required this.enabled,
    required this.maxDuration,
    required this.onTake,
    this.sendingLabel,
  });

  /// Whether a new take may start. A running one can always be stopped.
  final bool enabled;
  final Duration maxDuration;

  /// Gets the take once it's stopped, by a tap or by [maxDuration].
  final ValueChanged<VoiceTake> onTake;

  /// Set while something is being sent: a spinner replaces the mic, and this
  /// is what a screen reader says.
  final String? sendingLabel;

  Future<void> _press(BuildContext context, WidgetRef ref) async {
    final recording = ref.read(voiceRecordingProvider.notifier);
    if (ref.read(voiceRecordingProvider).isActive) {
      final take = await recording.finish();
      if (take != null) onTake(take);
      return;
    }
    // A clip playing over the take would be recorded into it.
    if (ref.exists(voicePlaybackProvider)) await ref.read(voicePlaybackProvider.notifier).pause();
    final started = await recording.start(onAutoStop: onTake, maxDuration: maxDuration);
    if (!started && context.mounted && !ref.read(voiceRecordingProvider).isActive) {
      showChummeToast(context, 'Microphone access is needed to record a voice message.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final isActive = ref.watch(voiceRecordingProvider.select((s) => s.isActive));
    final sending = sendingLabel;
    if (sending != null) {
      return Semantics(
        label: sending,
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: c.brandPrimary),
          ),
        ),
      );
    }
    return IconButton(
      tooltip: isActive ? 'Stop recording' : 'Record voice message',
      // A take must stay stoppable even if the socket drops mid-take, or it
      // is stranded with no way out.
      onPressed: isActive || enabled ? () => _press(context, ref) : null,
      color: isActive ? c.brandPrimary : c.textPrimary.withValues(alpha: 0.5),
      disabledColor: c.textPrimary.withValues(alpha: 0.2),
      icon: Icon(
        isActive ? PhosphorIconsFill.stopCircle : PhosphorIconsRegular.microphone,
        size: 22,
      ),
    );
  }
}

/// The status line while a take runs: a dot and the seconds left.
class VoiceRecordingBar extends StatelessWidget {
  const VoiceRecordingBar({super.key, required this.remaining});

  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final seconds = (remaining.inMilliseconds / 1000).ceil();
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: ChummeSpace.s2,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(color: c.brandPrimary, shape: BoxShape.circle),
              child: const SizedBox.square(dimension: 8),
            ),
            Text(
              'Recording... ${seconds}s',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: c.textPrimary.withValues(alpha: 0.6)),
            ),
          ],
        ),
      ),
    );
  }
}
