import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/room_message.dart';
import '../providers/voice_playback.dart';

/// A voice note: play / pause, its waveform, and its length. Port of RN
/// `components/ui/VoiceMessageBubble.tsx`.
///
/// Changes from RN: the waveform fills in as the clip plays (RN only dims it
/// until the first tick), tapping the waveform seeks, and while playing the
/// label counts up instead of showing the total.
class VoiceMessageBubble extends ConsumerWidget {
  const VoiceMessageBubble({
    super.key,
    required this.messageId,
    required this.note,
    required this.isOwn,
  });

  final String messageId;
  final VoiceNote note;
  final bool isOwn;

  /// RN draws 20 bars at 30% when a note has no waveform.
  static final _flat = List.filled(20, 0.3);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    // Only the playing bubble rebuilds on position ticks.
    final playback = ref.watch(
      voicePlaybackProvider.select((s) => s.messageId == messageId ? s : null),
    );
    final url = note.audioUrl;
    final canPlay = url != null && url.isNotEmpty;
    final status = playback?.status;

    final noteLength = Duration(milliseconds: (note.duration * 1000).round());
    final total = playback?.duration ?? noteLength;
    final position = playback?.position ?? Duration.zero;
    final progress = total > Duration.zero
        ? (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final label = playback != null && position > Duration.zero ? position : total;

    void toggle() => ref.read(voicePlaybackProvider.notifier).toggle(messageId, url!);

    final Widget glyph = switch (status) {
      VoiceStatus.loading => const SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: ChummePalette.white),
      ),
      VoiceStatus.failed => const Icon(PhosphorIconsBold.arrowClockwise, size: 18),
      VoiceStatus.playing => const Icon(PhosphorIconsFill.pause, size: 18),
      _ => const Icon(PhosphorIconsFill.play, size: 18),
    };
    final semantic = switch (status) {
      _ when !canPlay => 'Voice message, ${_format(noteLength)}, not available',
      VoiceStatus.loading => 'Loading voice message',
      VoiceStatus.failed => 'Couldn’t play voice message. Retry',
      VoiceStatus.playing => 'Pause voice message',
      _ => 'Play voice message, ${_format(noteLength)}',
    };

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: (isOwn ? ChummePalette.pinkLegacy : ChummePalette.grey600).withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(ChummeRadius.md),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: 10),
          child: Row(
            spacing: ChummeSpace.s3,
            children: [
              Semantics(
                button: true,
                enabled: canPlay,
                label: semantic,
                excludeSemantics: true,
                child: Material(
                  color: ChummePalette.pinkLegacy.withValues(alpha: canPlay ? 0.6 : 0.25),
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: canPlay ? toggle : null,
                    child: SizedBox.square(
                      dimension: 36,
                      child: IconTheme(
                        data: IconThemeData(
                          color: c.textPrimary.withValues(alpha: canPlay ? 1 : 0.5),
                        ),
                        child: Center(child: glyph),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ExcludeSemantics(
                  child: LayoutBuilder(
                    builder: (context, box) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: playback == null
                          ? null
                          : (d) => ref
                                .read(voicePlaybackProvider.notifier)
                                .seek(messageId, d.localPosition.dx / box.maxWidth, noteLength),
                      child: CustomPaint(
                        size: Size(box.maxWidth, 32),
                        painter: _WaveformPainter(
                          values: note.waveform.isEmpty ? _flat : note.waveform,
                          progress: progress,
                          played: c.brandPrimary,
                          unplayed: c.brandPrimary.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 36),
                child: Text(
                  _format(label),
                  textAlign: TextAlign.right,
                  style: t.labelSmall?.copyWith(
                    fontSize: ChummeType.bodySm,
                    fontWeight: FontWeight.w400,
                    letterSpacing: 0,
                    color: c.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// `m:ss`, as RN.
  static String _format(Duration d) {
    final s = d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
}

/// Bars from the note's waveform (0–1 each), filled up to [progress].
class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.values,
    required this.progress,
    required this.played,
    required this.unplayed,
  });

  final List<double> values;
  final double progress;
  final Color played;
  final Color unplayed;

  static const _gap = 2.0;
  static const _maxBars = 32;

  @override
  void paint(Canvas canvas, Size size) {
    final bars = _resample(values, math.max(1, math.min(_maxBars, values.length)));
    final n = bars.length;
    final w = math.max(1.5, (size.width - _gap * (n - 1)) / n);
    final playedPaint = Paint()..color = played;
    final unplayedPaint = Paint()..color = unplayed;
    for (var i = 0; i < n; i++) {
      final h = math.max(4.0, bars[i].clamp(0.0, 1.0) * size.height);
      final x = i * (w + _gap);
      final rect = Rect.fromLTWH(x, (size.height - h) / 2, w, h);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        (i + 0.5) / n <= progress ? playedPaint : unplayedPaint,
      );
    }
  }

  /// Averages [values] down to [count] bars.
  static List<double> _resample(List<double> values, int count) {
    if (values.length <= count) return values;
    final step = values.length / count;
    return [
      for (var i = 0; i < count; i++)
        () {
          final from = (i * step).floor();
          final to = math.max(from + 1, ((i + 1) * step).floor());
          final chunk = values.sublist(from, math.min(to, values.length));
          return chunk.reduce((a, b) => a + b) / chunk.length;
        }(),
    ];
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.progress != progress ||
      old.values != values ||
      old.played != played ||
      old.unplayed != unplayed;
}
