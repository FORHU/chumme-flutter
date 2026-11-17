import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../ds/tokens.dart';

/// The video's shape as it appears on screen.
///
/// [VideoPlayerValue.size] already is that shape: for a portrait phone clip,
/// stored landscape with a quarter-turn flag, video_player_android reports
/// the upright size. [VideoPlayerValue.rotationCorrection] only says how far
/// [VideoPlayer] turns the picture inside its box, so it must not flip the
/// size again (that turned portrait clips landscape).
extension VideoDisplayShape on VideoPlayerValue {
  Size get displaySize => size;

  /// Width over height on screen, or null before the size is known.
  double? get displayAspectRatio {
    final s = displaySize;
    return isInitialized && s.width > 0 && s.height > 0 ? s.width / s.height : null;
  }
}

/// Video controls that fade out while the video plays and nobody touches it.
/// Paused, they stay up.
mixin AutoHideControls<T extends StatefulWidget> on State<T> {
  static const hideAfter = Duration(seconds: 3);

  Timer? _hideTimer;
  bool controlsVisible = true;

  /// Shows the controls and, while [playing], hides them after [hideAfter].
  void showControls({required bool playing}) {
    _hideTimer?.cancel();
    if (!controlsVisible) setState(() => controlsVisible = true);
    if (playing) {
      _hideTimer = Timer(hideAfter, () {
        if (mounted) setState(() => controlsVisible = false);
      });
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }
}

/// Fades [child] with the controls. Hidden controls let taps through to the
/// video, which brings them back.
class FadingControls extends StatelessWidget {
  const FadingControls({super.key, required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : ChummeMotion.state,
        curve: ChummeMotion.stateCurve,
        child: child,
      ),
    );
  }
}

/// A round translucent button laid over a video.
class VideoOverlayButton extends StatelessWidget {
  const VideoOverlayButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.size = 32,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        // A 44pt hit area around the smaller visible circle.
        child: SizedBox.square(
          dimension: size < 44 ? 44 : size,
          child: Center(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: ChummePalette.black.withValues(alpha: 0.55),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: size * 0.5, color: ChummePalette.white),
            ),
          ),
        ),
      ),
    );
  }
}
