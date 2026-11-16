import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:video_player/video_player.dart';

import '../../../ds/tokens.dart';
import '../providers/inline_video.dart';
import 'video_controls.dart';

/// A chat video filling the screen. It drives the bubble's own [controller],
/// so playback carries on where it was when the page closes.
class VideoFullscreenPage extends ConsumerStatefulWidget {
  const VideoFullscreenPage({super.key, required this.messageId, required this.controller});

  final String messageId;
  final VideoPlayerController controller;

  static Future<void> open(
    BuildContext context, {
    required String messageId,
    required VideoPlayerController controller,
  }) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => VideoFullscreenPage(messageId: messageId, controller: controller),
      ),
    );
  }

  @override
  ConsumerState<VideoFullscreenPage> createState() => _VideoFullscreenPageState();
}

class _VideoFullscreenPageState extends ConsumerState<VideoFullscreenPage> with AutoHideControls {
  late bool _playing = widget.controller.value.isPlaying;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    widget.controller.addListener(_onValue);
    showControls(playing: _playing);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onValue);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _onValue() {
    final playing = widget.controller.value.isPlaying;
    if (playing == _playing) return;
    setState(() => _playing = playing);
    showControls(playing: playing);
  }

  Future<void> _toggle() async {
    final controller = widget.controller;
    if (controller.value.isPlaying) {
      await controller.pause();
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

  @override
  Widget build(BuildContext context) {
    final value = widget.controller.value;
    final atEnd = value.position >= value.duration && value.position > Duration.zero;

    return Scaffold(
      backgroundColor: ChummePalette.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            button: true,
            label: _playing ? 'Pause video' : (atEnd ? 'Replay video' : 'Play video'),
            excludeSemantics: true,
            onTap: _toggle,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _onTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: AspectRatio(
                      aspectRatio: value.displayAspectRatio ?? value.aspectRatio,
                      child: VideoPlayer(widget.controller),
                    ),
                  ),
                  FadingControls(
                    visible: controlsVisible,
                    child: Center(
                      child: Container(
                        width: 64,
                        height: 64,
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
                          size: 28,
                          color: ChummePalette.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(ChummeSpace.s2),
                child: FadingControls(
                  visible: controlsVisible,
                  child: VideoOverlayButton(
                    icon: PhosphorIconsBold.cornersIn,
                    label: 'Exit full screen',
                    size: 40,
                    onPressed: () => Navigator.of(context).pop(),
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
