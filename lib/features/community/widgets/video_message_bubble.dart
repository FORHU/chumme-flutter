import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:video_player/video_player.dart';

import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/room_message.dart';
import '../providers/inline_video.dart';

/// An uploaded video in a chat bubble. Tap to play or pause; it doesn't
/// autoplay, and only one video in the room plays at a time.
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

class _VideoMessageBubbleState extends ConsumerState<VideoMessageBubble> {
  VideoPlayerController? _controller;
  bool _loading = false;
  bool _failed = false;
  bool _playing = false;

  @override
  void dispose() {
    _controller?.removeListener(_onValue);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_loading) return;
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

  Future<void> _load({required bool play}) async {
    final url = widget.note.videoUrl;
    if (url == null || url.isEmpty) {
      setState(() => _failed = true);
      return;
    }
    setState(() {
      _loading = true;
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
          _failed = true;
        });
      }
      return;
    }
    if (!mounted) {
      await controller.dispose();
      return;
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
      return;
    }
    if (value.isPlaying != _playing) {
      setState(() => _playing = value.isPlaying);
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

    return Semantics(
      button: canPlay,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: canPlay ? _toggle : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 260),
          child: AspectRatio(
            aspectRatio: 16 / 9,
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
                    if (_controller case final controller?)
                      Center(
                        child: AspectRatio(
                          aspectRatio: controller.value.aspectRatio,
                          child: VideoPlayer(controller),
                        ),
                      ),
                    if (_loading)
                      const Center(
                        child: SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: ChummePalette.white,
                          ),
                        ),
                      )
                    else if (_failed)
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: ChummeSpace.s1,
                          children: [
                            const Icon(
                              PhosphorIconsRegular.warningCircle,
                              size: 24,
                              color: ChummePalette.white,
                            ),
                            Text(
                              'Video unavailable',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: ChummePalette.white, letterSpacing: 0),
                            ),
                          ],
                        ),
                      )
                    else
                      Center(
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
