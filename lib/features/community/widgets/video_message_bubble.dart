import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:video_player/video_player.dart';

import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/room_message.dart';
import '../providers/inline_video.dart';
import 'video_controls.dart';
import 'video_fullscreen_page.dart';

/// An uploaded video in a chat bubble, sized to the video's own shape. Tap to
/// play or pause; it doesn't autoplay, and only one video in the room plays at
/// a time. While it plays the controls fade out until the video is tapped.
class VideoMessageBubble extends ConsumerStatefulWidget {
  const VideoMessageBubble({
    super.key,
    required this.messageId,
    required this.note,
    required this.isOwn,
  });

  final String messageId;
  final VideoNote note;
  final bool isOwn;

  @override
  ConsumerState<VideoMessageBubble> createState() => _VideoMessageBubbleState();
}

class _VideoMessageBubbleState extends ConsumerState<VideoMessageBubble> with AutoHideControls {
  static const _maxWidth = 260.0;
  static const _maxHeight = 360.0;

  /// Shape of each video already loaded, by URL, so a bubble scrolled back
  /// into view starts at its real size instead of jumping from 16:9.
  static final _aspectRatios = <String, double>{};

  VideoPlayerController? _controller;
  bool _loading = false;
  bool _failed = false;
  bool _playing = false;
  bool _inFullscreen = false;
  Future<void>? _preload;

  /// It has played at least once. Until then the poster covers the player,
  /// which on Android can sit black before the first play.
  bool _started = false;

  bool get _hasPoster => widget.note.posterUrl != null;

  @override
  void initState() {
    super.initState();
    // With no poster, load up front (without playing) to learn the video's
    // shape and show its first frame. A failure here stays quiet; tapping
    // retries. With one, wait for the tap: a player per bubble is heavy, and
    // a phone runs out of video decoders with a few in view.
    if ((widget.note.videoUrl ?? '').isNotEmpty && !_hasPoster) {
      _preload = _load(play: false);
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onValue);
    // The fullscreen page still holds it; it's disposed when that closes.
    if (!_inFullscreen) _controller?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_loading) return;
    final preload = _preload;
    if (_controller == null && preload != null) {
      // Tapped while the first frame was still loading: finish that first.
      _preload = null;
      setState(() => _loading = true);
      await preload;
      if (!mounted) return;
      setState(() => _loading = false);
    }
    final controller = _controller;
    if (controller == null) {
      await _load(play: true);
      return;
    }
    if (controller.value.isPlaying) {
      await _pause();
      return;
    }
    if (controller.value.position >= controller.value.duration) {
      await controller.seekTo(Duration.zero);
    }
    ref.read(inlineVideoProvider.notifier).play(widget.messageId);
    await controller.play();
  }

  void _onTap() {
    if (_playing && !controlsVisible) {
      showControls(playing: true);
    } else {
      _toggle();
    }
  }

  Future<void> _load({required bool play}) async {
    final url = widget.note.videoUrl;
    if (url == null || url.isEmpty) {
      setState(() => _failed = true);
      return;
    }
    setState(() {
      _loading = play;
      _failed = false;
    });

    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
    } on Object catch (e) {
      Log.warn('[VideoMessage] Could not load $url: $e');
      await controller.dispose();
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = play;
        });
      }
      return;
    }
    if (!mounted || _controller != null) {
      await controller.dispose();
      return;
    }

    if (controller.value.displayAspectRatio case final ratio?) _aspectRatios[url] = ratio;
    controller.addListener(_onValue);
    setState(() {
      _controller = controller;
      _loading = false;
    });
    if (play) {
      ref.read(inlineVideoProvider.notifier).play(widget.messageId);
      await controller.play();
    }
  }

  void _onValue() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    final value = controller.value;
    if (value.hasError) {
      _fail();
      return;
    }
    if (value.isPlaying != _playing) {
      setState(() {
        _playing = value.isPlaying;
        if (value.isPlaying) _started = true;
      });
      showControls(playing: value.isPlaying);
      if (!value.isPlaying) ref.read(inlineVideoProvider.notifier).stop(widget.messageId);
    }
  }

  void _fail() {
    if (_failed) return;
    _controller?.removeListener(_onValue);
    setState(() {
      _failed = true;
      _playing = false;
    });
  }

  Future<void> _pause() async {
    final controller = _controller;
    if (controller == null) return;
    await controller.pause();
    ref.read(inlineVideoProvider.notifier).stop(widget.messageId);
  }

  Future<void> _openFullscreen() async {
    final controller = _controller;
    if (controller == null) return;
    _inFullscreen = true;
    await VideoFullscreenPage.open(context, messageId: widget.messageId, controller: controller);
    _inFullscreen = false;
    if (!mounted) {
      await controller.pause();
      await controller.dispose();
      return;
    }
    showControls(playing: _playing);
  }

  /// The server's shape comes first: it is measured from a frame with any
  /// black bars baked into the file left out, which the player can't know.
  /// Older videos have none, so the player's shape, turned upright, is next.
  double get _aspectRatio =>
      widget.note.aspectRatio ??
      _controller?.value.displayAspectRatio ??
      _aspectRatios[widget.note.videoUrl] ??
      16 / 9;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final duration = Duration(milliseconds: (widget.note.duration * 1000).round());
    final canPlay = (widget.note.videoUrl ?? '').isNotEmpty && !_failed;

    ref.listen<String?>(inlineVideoProvider, (previous, next) {
      if (next != widget.messageId && _playing) _pause();
    });
    ref.listen<bool>(inlineVideoSilencedProvider, (previous, next) {
      if (next && _playing) _pause();
    });

    final atEnd =
        _controller != null &&
        _controller!.value.position >= _controller!.value.duration &&
        _controller!.value.position > Duration.zero;
    final label = _failed
        ? 'Video message, ${_format(duration)}, unavailable'
        : _playing
        ? 'Pause video message'
        : atEnd
        ? 'Replay video message, ${_format(duration)}'
        : 'Play video message, ${_format(duration)}';

    // Wide videos take the full width; tall ones are capped in height and
    // narrow to keep their shape.
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxWidth, maxHeight: _maxHeight),
      child: AspectRatio(
        aspectRatio: _aspectRatio,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ChummePalette.black,
            borderRadius: BorderRadius.circular(ChummeRadius.md),
            border: Border.all(
              color: (widget.isOwn ? c.brandPrimary : c.hairlineLight).withValues(alpha: 0.5),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(ChummeRadius.md),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Semantics(
                  button: canPlay,
                  label: label,
                  excludeSemantics: true,
                  onTap: canPlay ? _toggle : null,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: canPlay ? _onTap : null,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_controller case final controller?) _CoverVideo(controller),
                        if (widget.note.posterUrl case final poster? when !_started && !_failed)
                          Image.network(
                            poster,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            excludeFromSemantics: true,
                            // A poster that won't load leaves the plain black
                            // box, which still plays on tap.
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        _centerOverlay(context, atEnd: atEnd),
                        if (!_loading && !_failed)
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: ChummePalette.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                _format(duration),
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: ChummePalette.white,
                                  letterSpacing: 0,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (_controller != null && !_failed)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: FadingControls(
                      visible: controlsVisible,
                      child: VideoOverlayButton(
                        icon: PhosphorIconsBold.cornersOut,
                        label: 'Full screen',
                        onPressed: _openFullscreen,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _centerOverlay(BuildContext context, {required bool atEnd}) {
    if (_loading) {
      return const Center(
        child: SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 2, color: ChummePalette.white),
        ),
      );
    }
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: ChummeSpace.s1,
          children: [
            const Icon(PhosphorIconsRegular.warningCircle, size: 24, color: ChummePalette.white),
            Text(
              'Video unavailable',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: ChummePalette.white, letterSpacing: 0),
            ),
          ],
        ),
      );
    }
    return FadingControls(
      visible: controlsVisible,
      child: Center(
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: ChummePalette.black.withValues(alpha: 0.55),
            shape: BoxShape.circle,
          ),
          child: Icon(
            _playing
                ? PhosphorIconsFill.pause
                : atEnd
                ? PhosphorIconsFill.arrowClockwise
                : PhosphorIconsFill.play,
            size: 20,
            color: ChummePalette.white,
          ),
        ),
      ),
    );
  }

  static String _format(Duration d) {
    final s = d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
}

/// The video filling the bubble edge to edge. When the bubble is the shape
/// of the picture inside a letterboxed or pillarboxed file, the centred
/// picture fills it and the black bars fall outside and are clipped. When the
/// shapes match, nothing is cut.
class _CoverVideo extends StatelessWidget {
  const _CoverVideo(this.controller);

  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, child) {
        final size = value.displaySize;
        if (size.isEmpty) return child!;
        return ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox.fromSize(size: size, child: child),
          ),
        );
      },
      child: VideoPlayer(controller),
    );
  }
}
