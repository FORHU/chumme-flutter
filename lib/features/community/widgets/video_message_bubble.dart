import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:video_player/video_player.dart';

import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/room_message.dart';
import '../providers/inline_video.dart';
import '../providers/media_links.dart';
import 'video_controls.dart';
import 'video_fullscreen_page.dart';
import 'viewport_visibility.dart';

/// An uploaded video in a chat bubble, sized to the video's own shape.
///
/// The most visible video on screen autoplays muted and on a loop (see
/// [videoAutoplayProvider]), and pauses once scrolled away. A tap on an
/// autoplaying video turns the sound on and plays it properly; after that a
/// tap plays or pauses. Only one video in the room plays at a time, and an
/// autoplaying one gives way to any video someone starts. While it plays the
/// controls fade out until the video is tapped.
class VideoMessageBubble extends ConsumerStatefulWidget {
  const VideoMessageBubble({
    super.key,
    required this.messageId,
    required this.note,
    required this.isOwn,
    this.fullWidth = false,
  });

  final String messageId;
  final VideoNote note;
  final bool isOwn;

  /// Fills the width it's given, like a feed post, instead of a capped chat
  /// bubble. A tall video is capped at most of the screen's height and
  /// centred on black.
  final bool fullWidth;

  @override
  ConsumerState<VideoMessageBubble> createState() => _VideoMessageBubbleState();
}

class _VideoMessageBubbleState extends ConsumerState<VideoMessageBubble> with AutoHideControls {
  static const _maxWidth = 260.0;
  static const _maxHeight = 360.0;

  /// In [VideoMessageBubble.fullWidth], how much of the screen's height a
  /// tall video may take.
  static const _fullWidthMaxHeightFactor = 0.62;

  /// Shape of each video already loaded, by file (its link without the
  /// signature, which changes), so a bubble scrolled back into view starts at
  /// its real size instead of jumping from 16:9.
  static final _aspectRatios = <String, double>{};

  /// The link this bubble last reported as not loading, so each dead link is
  /// reported once however often it fails.
  String? _reportedLink;

  /// Tells the room a link wouldn't load; it may have run out (see
  /// [mediaLinkFailuresProvider]). New links arrive in [didUpdateWidget].
  void _reportDeadLink(String? url) {
    if (url == null || url == _reportedLink) return;
    _reportedLink = url;
    // Can come mid-build (an image's error builder); providers can't change then.
    Future.microtask(() {
      if (mounted) ref.read(mediaLinkFailuresProvider.notifier).report();
    });
  }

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

  /// Playing muted on its own, not because someone pressed play.
  bool _autoplaying = false;

  /// Paused by hand while in view: autoplay leaves it alone until it has
  /// been scrolled away and back.
  bool _heldByUser = false;

  /// Its player wouldn't load for autoplay; don't keep trying on every frame.
  bool _autoplayGaveUp = false;

  late final VideoAutoplay _autoplay = ref.read(videoAutoplayProvider.notifier);

  void _onVisibility(double fraction) {
    if (fraction < autoplayVisibleFraction) _heldByUser = false;
    _autoplay.report(widget.messageId, fraction);
  }

  /// Whether this bubble should be autoplaying right now.
  bool get _wantsAutoplay {
    final inline = ref.read(inlineVideoProvider);
    return ref.read(videoAutoplayProvider) == widget.messageId &&
        !ref.read(inlineVideoSilencedProvider) &&
        (inline == null || inline == widget.messageId) &&
        !_heldByUser &&
        !_autoplayGaveUp &&
        !_failed &&
        !_inFullscreen &&
        // Reduce-motion users get still videos.
        !MediaQuery.disableAnimationsOf(context) &&
        (widget.note.videoUrl ?? '').isNotEmpty;
  }

  /// Starts or stops the muted autoplay to match [_wantsAutoplay]. Runs after
  /// the frame, as it can load a player.
  Future<void> _syncAutoplay() async {
    if (!mounted || _loading) return;
    final wants = _wantsAutoplay;
    if (wants && !_playing && !_autoplaying) {
      _autoplaying = true;
      if (_controller == null) {
        // Shared with a tap that lands meanwhile, which then takes over.
        await (_preload ??= _load(play: false));
        if (!mounted) return;
      }
      final controller = _controller;
      // A player that won't load isn't retried by autoplay; a tap still can.
      if (controller == null) _autoplayGaveUp = true;
      // Things may have moved on while the player loaded.
      if (controller == null || !_wantsAutoplay || !_autoplaying) {
        _autoplaying = false;
        return;
      }
      await controller.setVolume(0);
      await controller.setLooping(true);
      if (controller.value.position >= controller.value.duration) {
        await controller.seekTo(Duration.zero);
      }
      await controller.play();
      if (mounted) setState(() {});
    } else if (!wants && _autoplaying) {
      _autoplaying = false;
      await _controller?.pause();
      if (mounted) setState(() {});
    }
  }

  /// An autoplaying video the viewer tapped: sound on, play it for real.
  Future<void> _takeOver() async {
    final controller = _controller;
    _autoplaying = false;
    if (controller == null) return;
    ref.read(inlineVideoProvider.notifier).play(widget.messageId);
    await controller.setLooping(false);
    await controller.setVolume(1);
    if (!controller.value.isPlaying) await controller.play();
    if (mounted) {
      setState(() {});
      showControls(playing: true);
    }
  }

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

  /// The room fetched fresh links (the old ones had likely run out). A video
  /// that's playing keeps going on what it has; anything else starts over on
  /// the new link, poster first.
  @override
  void didUpdateWidget(VideoMessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.note.videoUrl == oldWidget.note.videoUrl) return;
    if (_playing || _inFullscreen) return;
    final old = _controller;
    if (old != null) {
      old.removeListener(_onValue);
      old.dispose();
    }
    _controller = null;
    _preload = null;
    _loading = false;
    _failed = false;
    _started = false;
    _autoplaying = false;
    _autoplayGaveUp = false;
    if ((widget.note.videoUrl ?? '').isNotEmpty && !_hasPoster) {
      _preload = _load(play: false);
    }
  }

  @override
  void dispose() {
    // Not during the tree's teardown: providers can't change mid-build.
    final autoplay = _autoplay;
    final id = widget.messageId;
    Future.microtask(() {
      try {
        autoplay.report(id, 0);
      } catch (_) {
        // The room went away with this bubble.
      }
    });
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
    if (_autoplaying) {
      await _takeOver();
      return;
    }
    if (controller.value.isPlaying) {
      _heldByUser = true;
      await _pause();
      return;
    }
    await controller.setLooping(false);
    await controller.setVolume(1);
    if (controller.value.position >= controller.value.duration) {
      await controller.seekTo(Duration.zero);
    }
    ref.read(inlineVideoProvider.notifier).play(widget.messageId);
    await controller.play();
  }

  void _onTap() {
    if (_autoplaying && _controller != null) {
      _takeOver();
    } else if (_playing && !controlsVisible) {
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
      Log.warn('[VideoMessage] Could not load ${mediaLinkKey(url)}: $e');
      await controller.dispose();
      _reportDeadLink(url);
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = play;
        });
      }
      return;
    }
    // Gone, already loaded, or the link changed meanwhile.
    if (!mounted || _controller != null || url != widget.note.videoUrl) {
      await controller.dispose();
      return;
    }

    if (controller.value.displayAspectRatio case final ratio?) {
      _aspectRatios[mediaLinkKey(url)] = ratio;
    }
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
      _reportDeadLink(widget.note.videoUrl);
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
    if (_autoplaying) await _takeOver();
    if (!mounted) return;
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
      _aspectRatios[mediaLinkKey(widget.note.videoUrl ?? '')] ??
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
    // Any of these can start or stop the muted autoplay.
    ref.watch(videoAutoplayProvider);
    ref.watch(inlineVideoProvider);
    ref.watch(inlineVideoSilencedProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncAutoplay());

    final atEnd =
        _controller != null &&
        _controller!.value.position >= _controller!.value.duration &&
        _controller!.value.position > Duration.zero;
    final label = _failed
        ? 'Video message, ${_format(duration)}, unavailable'
        : _autoplaying
        ? 'Play video message with sound, ${_format(duration)}'
        : _playing
        ? 'Pause video message'
        : atEnd
        ? 'Replay video message, ${_format(duration)}'
        : 'Play video message, ${_format(duration)}';

    final media = Stack(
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
                              // box, which still plays on tap. Its link may
                              // have run out; the room fetches new ones.
                              errorBuilder: (_, _, _) {
                                _reportDeadLink(poster);
                                return const SizedBox.shrink();
                              },
                            ),
                          _centerOverlay(context, atEnd: atEnd),
                          // Autoplay is silent; this says so, and that a tap
                          // brings the sound.
                          if (_autoplaying && _playing)
                            Positioned(
                              left: 8,
                              bottom: 8,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: ChummePalette.black.withValues(alpha: 0.65),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  PhosphorIconsFill.speakerSlash,
                                  size: 14,
                                  color: ChummePalette.white,
                                ),
                              ),
                            ),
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
              );

    if (widget.fullWidth) {
      return ViewportVisibility(
        onChanged: _onVisibility,
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth;
            final maxHeight = MediaQuery.sizeOf(context).height * _fullWidthMaxHeightFactor;
            final height = (width / _aspectRatio).clamp(0.0, maxHeight);
            return SizedBox(
              width: width,
              height: height,
              child: ColoredBox(
                color: ChummePalette.black,
                child: Center(
                  child: AspectRatio(aspectRatio: _aspectRatio, child: media),
                ),
              ),
            );
          },
        ),
      );
    }

    // Wide videos take the full width; tall ones are capped in height and
    // narrow to keep their shape.
    return ViewportVisibility(
      onChanged: _onVisibility,
      child: ConstrainedBox(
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
              child: media,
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
