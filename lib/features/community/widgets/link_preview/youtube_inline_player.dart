import 'dart:async';

import 'package:flutter/material.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../../../ds/tokens.dart';

/// YouTube's iframe player inside a chat bubble (RN `react-native-youtube-iframe`).
/// Autoplays unless [silenced]; pauses and mutes while a voice note owns the
/// room's audio, and resumes after.
class YouTubeInlinePlayer extends StatefulWidget {
  const YouTubeInlinePlayer({
    super.key,
    required this.videoId,
    required this.aspectRatio,
    required this.silenced,
    required this.onEnded,
  });

  final String videoId;
  final double aspectRatio;
  final bool silenced;
  final VoidCallback onEnded;

  @override
  State<YouTubeInlinePlayer> createState() => _YouTubeInlinePlayerState();
}

class _YouTubeInlinePlayerState extends State<YouTubeInlinePlayer> {
  late final _controller = YoutubePlayerController.fromVideoId(
    videoId: widget.videoId,
    autoPlay: !widget.silenced,
    params: YoutubePlayerParams(
      mute: widget.silenced,
      showFullscreenButton: true,
      strictRelatedVideos: true,
      showVideoAnnotations: false,
    ),
  );
  late final StreamSubscription<YoutubePlayerValue> _sub;

  @override
  void initState() {
    super.initState();
    _sub = _controller.listen((value) {
      if (value.playerState == PlayerState.ended) widget.onEnded();
    });
  }

  @override
  void didUpdateWidget(YouTubeInlinePlayer old) {
    super.didUpdateWidget(old);
    if (old.silenced == widget.silenced) return;
    if (widget.silenced) {
      unawaited(_controller.pauseVideo());
      unawaited(_controller.mute());
    } else {
      unawaited(_controller.unMute());
      unawaited(_controller.playVideo());
    }
  }

  @override
  void dispose() {
    unawaited(_sub.cancel());
    unawaited(_controller.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => YoutubePlayer(
    controller: _controller,
    aspectRatio: widget.aspectRatio,
    backgroundColor: ChummePalette.black,
    // A vertical drag on the player must scroll the chat, not go fullscreen.
    enableFullScreenOnVerticalDrag: false,
    autoFullScreen: false,
  );
}
