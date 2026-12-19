import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../community/providers/voice_playback.dart';
import '../../community/providers/voice_recording.dart';

/// The match room's composer: one mic button on a dock. Port of RN
/// `MatchComposer.tsx`, redesigned.
///
/// Voice only: a match room is people shouting at a game, not typing. Tap to
/// record, tap again (or hit the time limit) to send; the ✕ beside it throws
/// the take away. While it runs, an arc round the button counts the time down
/// and a halo pulses. The server still takes text, so adding a field later
/// needs no API change.
class MatchComposer extends ConsumerStatefulWidget {
  const MatchComposer({
    super.key,
    required this.accent,
    required this.onSendVoice,
    this.sideName,
    this.offlineNotice,
    this.conversationPrompt,
  });

  /// Your side's colour.
  final Color accent;

  /// Uploads and sends a take. Returns null once sent, or why not.
  final Future<String?> Function(VoiceTake take) onSendVoice;

  /// Your side's name, for "who hears this".
  final String? sideName;

  /// Why nothing can be sent right now, if so.
  final String? offlineNotice;

  /// What to talk about. Stays up through the take: that's when it's needed.
  final String? conversationPrompt;

  @override
  ConsumerState<MatchComposer> createState() => _MatchComposerState();
}

class _MatchComposerState extends ConsumerState<MatchComposer> {
  bool _isUploading = false;

  Future<void> _onPressed() async {
    final recording = ref.read(voiceRecordingProvider.notifier);
    if (ref.read(voiceRecordingProvider).isActive) {
      unawaited(HapticFeedback.lightImpact());
      final take = await recording.finish();
      if (take != null) await _sendTake(take);
      return;
    }
    // A clip playing over the take would be recorded into it.
    if (ref.exists(voicePlaybackProvider)) await ref.read(voicePlaybackProvider.notifier).pause();
    final started = await recording.start(onAutoStop: _sendTake);
    if (started) unawaited(HapticFeedback.mediumImpact());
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
    final maxSeconds = voiceNoteMaxDuration.inSeconds;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.bgCanvas,
        border: Border(top: BorderSide(color: c.hairlineLight)),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(ChummeRadius.lg)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          ChummeSpace.s4,
          ChummeSpace.s3,
          ChummeSpace.s4,
          ChummeSpace.s3 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: ChummeSpace.s2,
          children: [
            _Status(
              offlineNotice: showOffline ? widget.offlineNotice : null,
              uploading: _isUploading,
              recording: recording.isRecording,
              secondsLeft: seconds,
              maxSeconds: maxSeconds,
              sideName: widget.sideName,
              conversationPrompt: widget.conversationPrompt,
            ),
            Row(
              children: [
                SizedBox.square(
                  dimension: 48,
                  child: recording.isActive
                      ? _DiscardButton(onPressed: ref.read(voiceRecordingProvider.notifier).cancel)
                      : null,
                ),
                Expanded(
                  child: Center(
                    child: _MicButton(
                      accent: widget.accent,
                      active: recording.isActive,
                      recording: recording.isRecording,
                      uploading: _isUploading,
                      blocked: blocked,
                      fractionLeft: (seconds - 1) / maxSeconds,
                      onPressed: _onPressed,
                    ),
                  ),
                ),
                const SizedBox.square(dimension: 48),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The lines over the button: what it's doing, what to do and who hears it,
/// and what to talk about. Only the wording of the first two changes with the
/// state, never the height, so a take starting or ending doesn't shift the
/// messages above.
class _Status extends StatelessWidget {
  const _Status({
    required this.offlineNotice,
    required this.uploading,
    required this.recording,
    required this.secondsLeft,
    required this.maxSeconds,
    required this.sideName,
    this.conversationPrompt,
  });

  final String? offlineNotice;
  final bool uploading;
  final bool recording;
  final int secondsLeft;
  final int maxSeconds;
  final String? sideName;
  final String? conversationPrompt;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final audience = sideName != null ? '$sideName fans hear it' : null;
    String detailOf(String what) => [what, ?audience].join(' · ');
    String countdown(int seconds) => detailOf('${seconds}s left · tap to send');
    final idle = detailOf('Up to ${maxSeconds}s');
    final (String title, String? detail, Color? dot) = switch ((
      offlineNotice,
      uploading,
      recording,
    )) {
      (final notice?, _, _) => (notice, null, ChummePalette.orange400), // a wait, not an error
      (_, true, _) => ('Sending…', audience, null),
      (_, _, true) => ('Recording', countdown(secondsLeft), ChummePalette.red400),
      _ => ('Tap to record', idle, null),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        // The countdown changes every second, so it stays out of the live
        // region, which would read it out over the match.
        Semantics(
          container: true,
          liveRegion: offlineNotice != null || uploading,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: ChummeSpace.s2,
            children: [
              if (dot != null)
                DecoratedBox(
                  decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                  child: const SizedBox.square(dimension: 8),
                ),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: ChummeType.bodySm,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        // On a narrow screen or in large text one state's wording wraps where
        // another's doesn't. All are laid out, so the tallest sets the height.
        Stack(
          alignment: Alignment.topCenter,
          children: [
            for (final line in {idle, countdown(maxSeconds), ?detail})
              Visibility(
                visible: line == detail,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: Text(
                  line,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: ChummeType.caption,
                    color: c.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
        if (conversationPrompt != null)
          Text(
            conversationPrompt!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: ChummeType.caption, color: c.textSecondary),
          ),
      ],
    );
  }
}

/// A club colour can be anything from navy to Madrid's yellow: the glyph takes
/// whichever of white or black reads on it.
Color _onColor(Color color) =>
    color.computeLuminance() > 0.45 ? ChummePalette.black : ChummePalette.white;

/// The record / stop button, ringed. Idle the ring is a quiet outline in your
/// side's colour; recording it's the countdown, with a halo breathing out.
class _MicButton extends StatelessWidget {
  const _MicButton({
    required this.accent,
    required this.active,
    required this.recording,
    required this.uploading,
    required this.blocked,
    required this.fractionLeft,
    required this.onPressed,
  });

  final Color accent;

  /// A take is starting or running: the button stops it.
  final bool active;
  final bool recording;
  final bool uploading;
  final bool blocked;

  /// How much of the take's time is left, for the arc.
  final double fractionLeft;
  final VoidCallback onPressed;

  static const _size = 60.0;
  static const _ring = 72.0;

  @override
  Widget build(BuildContext context) {
    final fill = active ? ChummePalette.red500 : accent;
    final glyph = _onColor(fill);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return SizedBox.square(
      dimension: _ring + 8,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          _Halo(active: recording, color: ChummePalette.red500, size: _size),
          if (recording)
            SizedBox.square(
              dimension: _ring,
              child: TweenAnimationBuilder<double>(
                // Lands on each whole second as it arrives, so the arc sweeps
                // instead of ticking.
                tween: Tween(begin: 1, end: fractionLeft.clamp(0.0, 1.0)),
                duration: reduceMotion ? Duration.zero : const Duration(seconds: 1),
                builder: (context, value, _) => CircularProgressIndicator(
                  value: value,
                  strokeWidth: 3,
                  strokeCap: StrokeCap.round,
                  color: ChummePalette.red400,
                  backgroundColor: context.chumme.colors.textPrimary.withValues(alpha: 0.12),
                ),
              ),
            )
          else
            Container(
              width: _ring,
              height: _ring,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: accent.withValues(alpha: blocked ? 0.2 : 0.45), width: 2),
              ),
            ),
          Semantics(
            button: true,
            enabled: !blocked,
            label: active ? 'Stop and send voice message' : 'Record a voice message',
            excludeSemantics: true,
            child: Opacity(
              opacity: blocked ? 0.5 : 1,
              child: Material(
                color: fill,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: blocked ? null : onPressed,
                  child: SizedBox.square(
                    dimension: _size,
                    child: Center(
                      child: uploading
                          ? SizedBox.square(
                              dimension: 24,
                              child: CircularProgressIndicator(strokeWidth: 2, color: glyph),
                            )
                          : Icon(
                              active ? PhosphorIconsFill.stop : PhosphorIconsFill.microphone,
                              size: 28,
                              color: glyph,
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

/// A soft disc breathing out from behind the button while a take runs. Holds
/// still under reduced motion.
class _Halo extends StatefulWidget {
  const _Halo({required this.active, required this.color, required this.size});

  final bool active;
  final Color color;
  final double size;

  @override
  State<_Halo> createState() => _HaloState();
}

class _HaloState extends State<_Halo> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: ChummeMotion.pulse * 2,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Halo old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.active && !MediaQuery.disableAnimationsOf(context);
    if (run && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!run && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = Curves.easeOut.transform(_pulse.value);
        return Opacity(
          opacity: _pulse.isAnimating ? 0.4 * (1 - t) : 0,
          child: Transform.scale(
            scale: 1 + 0.5 * t,
            child: DecoratedBox(
              decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
              child: SizedBox.square(dimension: widget.size),
            ),
          ),
        );
      },
    ),
  );
}

/// Throws the running take away.
class _DiscardButton extends StatelessWidget {
  const _DiscardButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Semantics(
      button: true,
      label: 'Discard recording',
      excludeSemantics: true,
      child: Material(
        color: c.textPrimary.withValues(alpha: 0.08),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Center(child: Icon(PhosphorIconsBold.x, size: 18, color: c.textSecondary)),
        ),
      ),
    );
  }
}
