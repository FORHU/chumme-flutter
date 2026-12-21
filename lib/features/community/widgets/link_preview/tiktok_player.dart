import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../ds/tokens.dart';
import '../../data/link_preview.dart';
import '../inline_autoplay.dart';
import 'embed_web_view.dart';

/// TikTok's official embed player (tiktok.com/player/v1) in a WebView. Port of
/// RN `TikTokPlayer.tsx`.
///
/// The player is iframed by a tiny wrapper page because its control API is
/// postMessage between parent and iframe: the wrapper relays commands in and
/// the player's events out.
///
/// With [autoplay] off it rests on the video's first frame until [active] turns
/// true, or the viewer starts it with TikTok's own play button; [onPlaying] says
/// when they do. A resting player ignores every command, so becoming [active]
/// reloads it as an autoplaying one. That one starts muted, and drops an unMute
/// sent before it's playing (checked 2026-12-21).
class TikTokPlayer extends StatefulWidget {
  const TikTokPlayer({
    super.key,
    required this.videoId,
    required this.silenced,
    this.autoplay = true,
    this.active = true,
    this.onPlaying,
    this.onEnded,
  });

  final String videoId;

  /// A voice note owns the room's audio: pause and mute.
  final bool silenced;
  final bool autoplay;

  /// Whether this is the video that should be playing: starts it, and pauses
  /// it once another takes over or it's scrolled away.
  final bool active;
  final VoidCallback? onPlaying;
  final VoidCallback? onEnded;

  @override
  State<TikTokPlayer> createState() => _TikTokPlayerState();
}

/// The wrapper claims TikTok's origin, so the embed sees the referrer it gets
/// on TikTok's own embeds. Only this exact URL may load in the top frame.
const _baseUrl = 'https://www.tiktok.com/';

/// TikTok player `onStateChange` values.
const _stateEnded = 0;
const _statePlaying = 1;
const _statePaused = 2;
const _stateBuffering = 3;

class _TikTokPlayerState extends State<TikTokPlayer> with PausesInBackground {
  late final WebViewController _controller = embedWebViewController(
    html: _wrapperHtml(tiktokPlayerUrl(widget.videoId, autoplay: _autoplayLoaded)),
    baseUrl: _baseUrl,
    background: ChummePalette.black,
    onMessage: _onMessage,
  );

  /// The wrapper page is up and can load another player.
  bool _pageReady = false;

  /// The page holds the autoplaying player, not the resting one.
  late bool _autoplayLoaded = widget.autoplay || widget.active;
  bool _ready = false;
  bool _playing = false;

  /// Paused by a voice note, so it picks up again when the note ends.
  bool _pausedForVoice = false;
  bool _pausedForBackground = false;

  /// Told to play by [_start] rather than by the viewer.
  late bool _startedByUs = _autoplayLoaded;

  void _start() {
    if (_playing) return;
    if (_ready) {
      _startedByUs = true;
      _send(const ['unMute', 'play']);
    } else if (_pageReady && !_autoplayLoaded) {
      _startedByUs = _autoplayLoaded = true;
      final url = tiktokPlayerUrl(widget.videoId);
      _controller.runJavaScript('window.ttLoad(${jsonEncode(url)});');
    }
  }

  @override
  void onBackground() {
    _pausedForBackground = _playing;
    _send(const ['pause']);
  }

  @override
  void onForeground() {
    if (_pausedForBackground && widget.active && !widget.silenced) _start();
    _pausedForBackground = false;
  }

  void _send(List<String> commands) {
    if (!_ready) return;
    _controller.runJavaScript(commands.map((c) => 'window.ttCommand(${jsonEncode(c)});').join());
  }

  void _onMessage(Map<String, dynamic> data) {
    if (data['type'] == 'wrapperReady') {
      _pageReady = true;
      if (widget.active && !widget.silenced) _start();
    } else if (data['type'] == 'onPlayerReady') {
      _ready = true;
    } else if (data['type'] == 'onStateChange') {
      // Neither playing nor paused, so nothing changes hands over it.
      if (data['value'] == _stateBuffering) return;
      final playing = data['value'] == _statePlaying;
      if (playing && !_playing) {
        if (!_startedByUs) {
          widget.onPlaying?.call();
        } else if (widget.silenced) {
          // A voice note started while the player was loading.
          _pausedForVoice = true;
          _send(['pause', 'mute']);
        } else if (!widget.active && !widget.autoplay) {
          // Scrolled away while it was still loading.
          _send(['pause']);
        } else {
          _send(['unMute']);
        }
      }
      _playing = playing;
      if (data['value'] == _statePaused || data['value'] == _stateEnded) _startedByUs = false;
      if (data['value'] == _stateEnded) widget.onEnded?.call();
    }
  }

  @override
  void didUpdateWidget(TikTokPlayer old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      if (!widget.active) {
        _send(['pause']);
      } else if (widget.silenced) {
        // Its turn came under a voice note: it starts when the note ends.
        _pausedForVoice = true;
      } else {
        _start();
      }
    }
    if (old.silenced != widget.silenced) {
      if (widget.silenced) {
        _pausedForVoice = _playing || _startedByUs || widget.autoplay;
        _send(['pause', 'mute']);
      } else {
        _send(['unMute']);
        if (_pausedForVoice && (widget.active || widget.autoplay)) _start();
        _pausedForVoice = false;
      }
    }
  }

  @override
  void dispose() {
    // The WebView outlives its widget until it's collected; don't let it play on.
    unawaited(_controller.loadHtmlString('<html></html>'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);
}

String _wrapperHtml(String playerUrl) =>
    '''
<!doctype html>
<html>
<head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<style>
  html, body { margin: 0; height: 100%; background: #000; overflow: hidden; }
  iframe { display: block; border: 0; width: 100%; height: 100%; }
</style>
</head>
<body>
<iframe id="player" src="$playerUrl"
  allow="autoplay; fullscreen; encrypted-media; picture-in-picture" allowfullscreen></iframe>
<script>
  var frame = document.getElementById('player');
  window.ttCommand = function (type) {
    if (frame.contentWindow) {
      frame.contentWindow.postMessage({ type: type, 'x-tiktok-player': true }, '*');
    }
  };
  window.ttLoad = function (url) { frame.src = url; };
  window.addEventListener('message', function (event) {
    var data = event.data;
    if (!data || !data['x-tiktok-player'] || !window.$bridgeName) return;
    window.$bridgeName.postMessage(JSON.stringify({ type: data.type, value: data.value }));
  });
  if (window.$bridgeName) window.$bridgeName.postMessage(JSON.stringify({ type: 'wrapperReady' }));
</script>
</body>
</html>''';
