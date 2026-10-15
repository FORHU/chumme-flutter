import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/logging/logger.dart';
import '../tokens.dart';

/// A muted, looping video that fills its parent, with a [scrim] over it so
/// text stays readable. RN: `useVideoPlayer` + `VideoView contentFit="cover"`
/// behind the auth screens.
///
/// Decoration only, so it never gets in the way:
/// - It fades in once the first frame is ready. Until then, and if the video
///   can't load (offline, bad URL, a platform without a player), it renders
///   nothing and whatever sits behind it shows through.
/// - Changing [url] keeps the old video up until the new one is ready, so
///   switching slides doesn't flash.
/// - It pauses while its route is covered by another and when the user has
///   asked for reduced motion. (`video_player` itself pauses it while the app
///   is in the background.)
/// - It mixes with other audio rather than stealing focus; the track is muted
///   anyway, but a music app shouldn't stop someone's music for a backdrop.
///
/// Put it in a [Stack] under the screen content:
///
/// ```dart
/// Stack(fit: StackFit.expand, children: [
///   ChummeBackgroundVideo(url: url),
///   content,
/// ])
/// ```
class ChummeBackgroundVideo extends StatefulWidget {
  const ChummeBackgroundVideo({super.key, required this.url, this.scrim});

  final String url;

  /// Drawn over the video. Defaults to an even 60% black.
  final Gradient? scrim;

  @override
  State<ChummeBackgroundVideo> createState() => _ChummeBackgroundVideoState();
}

class _ChummeBackgroundVideoState extends State<ChummeBackgroundVideo> {
  static const _fade = Duration(milliseconds: 500);
  static final _defaultScrim = LinearGradient(
    colors: [
      ChummePalette.black.withValues(alpha: 0.6),
      ChummePalette.black.withValues(alpha: 0.6),
    ],
  );

  VideoPlayerController? _active;
  VideoPlayerController? _loading;
  bool _routeVisible = true;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _load(widget.url);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeVisible = TickerMode.valuesOf(context).enabled;
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncPlayback();
  }

  @override
  void didUpdateWidget(ChummeBackgroundVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _load(widget.url);
  }

  @override
  void dispose() {
    // A controller still initializing is disposed by _load when it finishes.
    _loading = null;
    _active?.dispose();
    super.dispose();
  }

  Future<void> _load(String url) async {
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _loading = controller;
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0);
    } on Object catch (e) {
      // Decoration: fall back to what's behind it, but leave a trace.
      Log.warn('Background video failed to load ($url): $e');
      if (_loading == controller) _loading = null;
      await controller.dispose();
      return;
    }
    // Disposed, or a newer url superseded this one while it loaded.
    if (!mounted || _loading != controller) {
      await controller.dispose();
      return;
    }
    final previous = _active;
    setState(() {
      _active = controller;
      _loading = null;
    });
    _syncPlayback();
    // The old VideoPlayer widget is still in this frame's tree.
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  void _syncPlayback() {
    final controller = _active;
    if (controller == null) return;
    final shouldPlay = _routeVisible && !_reduceMotion;
    if (shouldPlay && !controller.value.isPlaying) {
      _ignoreErrors(controller.play());
    } else if (!shouldPlay && controller.value.isPlaying) {
      _ignoreErrors(controller.pause());
    }
  }

  /// play/pause are fire-and-forget here; a failure just leaves the backdrop
  /// still, it isn't worth an unhandled async error.
  Future<void> _ignoreErrors(Future<void> action) async {
    try {
      await action;
    } on Object catch (e) {
      Log.warn('Background video play/pause failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _active;
    final size = controller?.value.size ?? Size.zero;
    return ExcludeSemantics(
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: controller == null ? 0 : 1,
          duration: _fade,
          child: controller == null || size.isEmpty
              ? const SizedBox.expand()
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    // `cover`: scale the video to fill, cropping the overflow.
                    ClipRect(
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox.fromSize(size: size, child: VideoPlayer(controller)),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(gradient: widget.scrim ?? _defaultScrim),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
