import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../providers/karaoke_state.dart';

const _recordSize = 72.0;

/// 48dp glass circle with a caption. Disabled means dimmed, never hidden. RN
/// `SlotButton` in `RecordingControls.tsx`.
class SlotButton extends StatelessWidget {
  const SlotButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.disabled = false,
    this.busy = false,
    this.semanticLabel,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool disabled;
  final bool busy;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final off = disabled || busy;

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 64),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: ChummeSpace.s1,
        children: [
          // Dimmed when disabled; a busy control keeps its strength, with a
          // spinner where the glyph was.
          Opacity(
            opacity: disabled ? 0.35 : 1,
            child: ChummeIconButton(
              size: 48,
              semanticLabel: semanticLabel ?? label,
              onPressed: off ? null : onPressed,
              icon: busy
                  ? SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.textPrimary),
                    )
                  : Icon(icon),
            ),
          ),
          ExcludeSemantics(
            child: Text(
              label,
              maxLines: 1,
              style: t.bodySmall?.copyWith(
                fontSize: ChummeType.caption,
                color: c.textSecondary.withValues(alpha: disabled ? 0.35 : 1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Save, shown once the host has a take: brand fill at slot width, with a busy
/// state. RN `SaveButton`.
class SaveButton extends StatelessWidget {
  const SaveButton({
    super.key,
    required this.onPressed,
    required this.loading,
    required this.disabled,
  });

  final VoidCallback onPressed;
  final bool loading;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final off = disabled || loading;

    return Opacity(
      opacity: disabled && !loading ? ChummeOpacity.disabled : 1,
      child: ChummePressable(
        onPressed: off ? null : onPressed,
        focusShape: const StadiumBorder(),
        semanticLabel: loading ? 'Saving recording' : 'Save recording',
        semanticValue: loading ? 'Busy' : null,
        child: Container(
          height: 48,
          constraints: const BoxConstraints(minWidth: 76),
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
          decoration: ShapeDecoration(shape: const StadiumBorder(), color: chumme.fills.brandBtn),
          // The slot is a third of what is left beside the record button, which
          // is narrower than the button on a small phone: scale down to fit.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: ChummeSpace.s1,
              children: [
                if (loading)
                  SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: c.textOnBrand),
                  )
                else
                  Icon(PhosphorIconsBold.check, size: 18, color: c.textOnBrand),
                Text(
                  loading ? 'Saving' : 'Save',
                  style: t.titleSmall?.copyWith(color: c.textOnBrand),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The big round button. Solid brand, glyph only: recording shows as shape
/// (circle → square), a ring, the strip's REC text and the label, never colour
/// alone. RN `RecordButton`.
class _RecordButton extends StatefulWidget {
  const _RecordButton({
    required this.active,
    required this.recording,
    required this.disabled,
    required this.onPressed,
  });

  final bool active;
  final bool recording;
  final bool disabled;
  final VoidCallback onPressed;

  @override
  State<_RecordButton> createState() => _RecordButtonState();
}

class _RecordButtonState extends State<_RecordButton> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(_RecordButton old) {
    super.didUpdateWidget(old);
    _syncPulse();
  }

  void _syncPulse() {
    final animate = widget.recording && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!animate && (_pulse.isAnimating || _pulse.value != 0)) {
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
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return SizedBox.square(
      dimension: _recordSize + 24,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (widget.recording) ...[
            // The still ring is the reduced-motion cue; the pulse rides on it.
            ExcludeSemantics(
              child: Container(
                width: _recordSize + 12,
                height: _recordSize + 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: c.glowBrand, width: 2),
                ),
              ),
            ),
            if (!reduceMotion)
              ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (_, _) {
                    final t = Curves.easeOutQuad.transform(_pulse.value);
                    return Opacity(
                      opacity: 0.55 * (1 - t),
                      child: Transform.scale(
                        scale: 1 + t * 0.35,
                        child: Container(
                          width: _recordSize,
                          height: _recordSize,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: c.glowBrand),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
          Opacity(
            opacity: widget.disabled ? ChummeOpacity.disabled : 1,
            child: ChummePressable(
              onPressed: widget.disabled ? null : widget.onPressed,
              focusShape: const CircleBorder(),
              semanticLabel: widget.recording
                  ? 'Stop recording'
                  : widget.active
                  ? 'Stop playback'
                  : 'Start recording',
              child: Container(
                width: _recordSize,
                height: _recordSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: c.brandPrimary),
                child: widget.active
                    ? Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: c.textOnBrand,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      )
                    : Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(color: c.textOnBrand, shape: BoxShape.circle),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The control row: a slot each side of the record button, plus an extra slot
/// once a take is ready. Empty slots keep their width, so nothing shifts. RN
/// `RecordingControls`.
class RecordingControls extends StatelessWidget {
  const RecordingControls({
    super.key,
    required this.mode,
    required this.isActive,
    required this.isLoaded,
    required this.onRecordToggle,
    this.start,
    this.end,
    this.extra,
  });

  final ControlsMode mode;

  /// Recording, or the backing track playing: the button acts as Stop.
  final bool isActive;
  final bool isLoaded;
  final VoidCallback onRecordToggle;

  /// Logical slots, so they follow the reading direction.
  final Widget? start;
  final Widget? end;

  /// Between [start] and the button, in [ControlsMode.takeReady] only.
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    Widget slot(Widget? child) => Expanded(child: Center(child: child));

    return Container(
      height: 100,
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
      child: Row(
        children: [
          slot(start),
          if (mode == ControlsMode.takeReady && extra != null) slot(extra),
          SizedBox(
            width: _recordSize + 32,
            child: Center(
              child: _RecordButton(
                active: isActive,
                recording: mode == ControlsMode.recording,
                disabled: mode == ControlsMode.countdown || (!isLoaded && !isActive),
                onPressed: onRecordToggle,
              ),
            ),
          ),
          slot(end),
        ],
      ),
    );
  }
}
