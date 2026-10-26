import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/music_models.dart';

/// A thin progress line you can drag, with elapsed and remaining time under
/// it. RN `SeekBar`.
///
/// While you drag, the thumb follows your finger; the player is only told
/// where to go when you let go, so scrubbing doesn't stutter the audio.
class SeekBar extends StatefulWidget {
  const SeekBar({super.key, required this.position, required this.duration, required this.onSeek});

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  /// Milliseconds under the finger, or null when not dragging.
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final total = widget.duration.inMilliseconds.toDouble();
    final shown = (_dragging ?? widget.position.inMilliseconds.toDouble()).clamp(
      0,
      total > 0 ? total : 1,
    );
    final remaining = total > 0 ? Duration(milliseconds: (total - shown).round()) : Duration.zero;
    final label = t.bodySmall?.copyWith(color: c.textMuted, fontSize: ChummeType.bodySm);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 2,
            activeTrackColor: c.brandPrimary,
            inactiveTrackColor: c.textMuted.withValues(alpha: 0.35),
            thumbColor: c.textPrimary,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6, elevation: 0),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            overlayColor: c.textPrimary.withValues(alpha: 0.12),
            trackShape: const RectangularSliderTrackShape(),
          ),
          child: Slider(
            value: shown.toDouble(),
            max: total > 0 ? total : 1,
            semanticFormatterCallback: (v) => formatSeconds(v / 1000),
            // Nothing to seek until the length is known.
            onChanged: total > 0 ? (v) => setState(() => _dragging = v) : null,
            onChangeEnd: (v) {
              setState(() => _dragging = null);
              widget.onSeek(Duration(milliseconds: v.round()));
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(formatSeconds(shown / 1000).ifEmpty('0:00'), style: label),
              Text(
                '-${formatSeconds(remaining.inMilliseconds / 1000).ifEmpty('0:00')}',
                style: label,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
