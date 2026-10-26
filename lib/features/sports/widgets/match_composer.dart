import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../community/providers/voice_playback.dart';
import '../../community/providers/voice_recording.dart';

/// The match room's composer: one mic button. Port of RN `MatchComposer.tsx`.
///
/// Voice only: a match room is people shouting at a game, not typing. Tap to
/// record, tap again (or hit the time limit) to send. The server still takes
/// text, so adding a field later needs no API change.
class MatchComposer extends ConsumerStatefulWidget {
  const MatchComposer({
    super.key,
    required this.accent,
    required this.onSendVoice,
    this.offlineNotice,
  });

  /// Your side's colour.
  final Color accent;

  /// Uploads and sends a take. Returns null once sent, or why not.
  final Future<String?> Function(VoiceTake take) onSendVoice;

  /// Why nothing can be sent right now, if so.
  final String? offlineNotice;

  @override
  ConsumerState<MatchComposer> createState() => _MatchComposerState();
}

class _MatchComposerState extends ConsumerState<MatchComposer> {
  bool _isUploading = false;

  Future<void> _onPressed() async {
    final recording = ref.read(voiceRecordingProvider.notifier);
    if (ref.read(voiceRecordingProvider).isActive) {
      final take = await recording.finish();
      if (take != null) await _sendTake(take);
      return;
    }
    // A clip playing over the take would be recorded into it.
    if (ref.exists(voicePlaybackProvider)) await ref.read(voicePlaybackProvider.notifier).pause();
    final started = await recording.start(onAutoStop: _sendTake);
    if (!started && mounted && !ref.read(voiceRecordingProvider).isActive) {
      showChummeToast(context, 'Microphone access is needed to record a voice message.');
    }
  }

  Future<void> _sendTake(VoiceTake take) async {
    if (!mounted) {
      take.discard();
      return;
    }
    setState(() => _isUploading = true);
    final error = await widget.onSendVoice(take);
    if (!mounted) return;
    setState(() => _isUploading = false);
    if (error != null) showChummeToast(context, error);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final recording = ref.watch(voiceRecordingProvider);
    // A take already running stays stoppable if the connection drops.
    final showOffline = widget.offlineNotice != null && !recording.isActive && !_isUploading;
    final blocked = _isUploading || showOffline;
    final seconds = ((recording.remaining ?? Duration.zero).inMilliseconds / 1000).ceil();
    final caption = TextStyle(
      fontSize: ChummeType.bodySm,
      color: c.textPrimary.withValues(alpha: 0.6),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ChummeSpace.s4,
        ChummeSpace.s2,
        ChummeSpace.s4,
        ChummeSpace.s3,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: ChummeSpace.s2,
        children: [
          Semantics(
            liveRegion: showOffline,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: ChummeSpace.s2,
              children: [
                if (showOffline)
                  // Amber: a wait, not an error.
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      color: ChummePalette.orange400,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(dimension: 8),
                  ),
                Flexible(
                  child: Text(
                    showOffline
                        ? widget.offlineNotice!
                        : _isUploading
                        ? 'Sending…'
                        : recording.isRecording
                        ? 'Recording — ${seconds}s left. Tap to send.'
                        : 'Tap to record',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: caption,
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            button: true,
            enabled: !blocked,
            label: recording.isActive ? 'Stop and send voice message' : 'Record a voice message',
            excludeSemantics: true,
            child: Opacity(
              opacity: blocked ? 0.5 : 1,
              child: Material(
                color: recording.isActive ? ChummePalette.red500 : widget.accent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: blocked ? null : _onPressed,
                  child: SizedBox.square(
                    dimension: 56,
                    child: Center(
                      child: _isUploading
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ChummePalette.white,
                              ),
                            )
                          : Icon(
                              recording.isActive
                                  ? PhosphorIconsFill.stop
                                  : PhosphorIconsFill.microphone,
                              size: 26,
                              color: ChummePalette.white,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
