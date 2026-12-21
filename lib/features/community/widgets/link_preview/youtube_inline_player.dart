import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../../../core/logging/logger.dart';
import '../../../../ds/tokens.dart';
import '../../data/link_preview.dart';
import '../inline_autoplay.dart';

/// YouTube's iframe player inside a chat bubble (RN `react-native-youtube-iframe`).
/// Autoplays unless [silenced]; pauses and mutes while a voice note owns the
/// room's audio, and resumes after.
///
/// Shows the package's WebView itself rather than its `YoutubePlayer` widget:
/// that one floats the video in an overlay over the whole app, where a drag on
/// it can't scroll the feed underneath.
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

class _YouTubeInlinePlayerState extends State<YouTubeInlinePlayer> with PausesInBackground {
  late final _controller = YoutubePlayerController(
    key: widget.videoId,
    params: YoutubePlayerParams(
      mute: widget.silenced,
      showFullscreenButton: true,
      strictRelatedVideos: true,
      showVideoAnnotations: false,
    ),
  );
  late final StreamSubscription<YoutubePlayerValue> _sub;

  /// Moves the one WebView between the card and full screen without a reload.
  final _webView = GlobalKey();
  final _overlay = OverlayPortalController();
  bool _fullscreen = false;

  /// When full screen was last entered or left. The resize can pause the video.
  final _sinceToggle = Stopwatch();
  bool _wasPlaying = false;
  bool _playing = false;

  /// The player has something to show; until then the thumbnail covers it.
  bool _loaded = false;

  /// Paused by leaving the app, so it picks up again on the way back.
  bool _pausedForBackground = false;

  @override
  void onBackground() {
    _pausedForBackground = _playing;
    _controller.pauseVideo().ignore();
  }

  @override
  void onForeground() {
    if (_pausedForBackground && !widget.silenced) _controller.playVideo().ignore();
    _pausedForBackground = false;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_controller.webViewController.setBackgroundColor(ChummePalette.black));
    unawaited(_load());
    _sub = _controller.listen((value) {
      final fullscreen = value.fullScreenOption.enabled;
      if (fullscreen != _fullscreen) _setFullscreen(fullscreen);
      if (value.playerState == PlayerState.paused &&
          _wasPlaying &&
          _sinceToggle.isRunning &&
          _sinceToggle.elapsedMilliseconds < 600) {
        _wasPlaying = false;
        _controller.playVideo().ignore();
      }
      if (!_loaded &&
          (value.hasError ||
              (value.playerState != PlayerState.unknown &&
                  value.playerState != PlayerState.unStarted))) {
        setState(() => _loaded = true);
      }
      _playing =
          value.playerState == PlayerState.playing || value.playerState == PlayerState.buffering;
      if (value.playerState == PlayerState.ended) widget.onEnded();
    });
  }

  @override
  void didUpdateWidget(YouTubeInlinePlayer old) {
    super.didUpdateWidget(old);
    if (old.silenced == widget.silenced) return;
    if (widget.silenced) {
      _controller.pauseVideo().ignore();
      _controller.mute().ignore();
    } else {
      _controller.unMute().ignore();
      _controller.playVideo().ignore();
    }
  }

  /// Commands wait for YouTube's page, and give up on it after 30 seconds.
  Future<void> _load() async {
    try {
      await _controller.initWithParams(params: _controller.params);
      widget.silenced
          ? await _controller.cueVideoById(videoId: widget.videoId)
          : await _controller.loadVideoById(videoId: widget.videoId);
    } on Object catch (e) {
      Log.warn('[YouTube] Could not load ${widget.videoId}: $e');
      if (mounted) widget.onEnded();
    }
  }

  void _setFullscreen(bool on) {
    if (!mounted) return;
    _wasPlaying = _playing;
    _sinceToggle
      ..reset()
      ..start();
    setState(() => _fullscreen = on);
    on ? _overlay.show() : _overlay.hide();
  }

  @override
  void dispose() {
    unawaited(_sub.cancel());
    unawaited(_controller.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final thumbnails = youtubeThumbnailUrls(widget.videoId);
    final video = WebViewWidget(key: _webView, controller: _controller.webViewController);
    return PopScope(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreen) _controller.exitFullScreen();
      },
      child: OverlayPortal(
        controller: _overlay,
        overlayLocation: OverlayChildLocation.rootOverlay,
        overlayChildBuilder: (_) => ColoredBox(
          color: ChummePalette.black,
          child: SafeArea(
            child: Center(
              child: AspectRatio(
                aspectRatio: widget.aspectRatio,
                child: _fullscreen ? video : null,
              ),
            ),
          ),
        ),
        child: AspectRatio(
          aspectRatio: widget.aspectRatio,
          child: _fullscreen
              ? const ColoredBox(color: ChummePalette.black)
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    video,
                    if (!_loaded)
                      IgnorePointer(
                        child: Image.network(
                          thumbnails.preferred,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => Image.network(
                            thumbnails.fallback,
                            fit: BoxFit.cover,
                            excludeFromSemantics: true,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
