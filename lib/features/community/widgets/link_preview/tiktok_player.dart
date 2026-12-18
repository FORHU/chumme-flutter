import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../ds/tokens.dart';
import '../../data/link_preview.dart';
import 'embed_web_view.dart';

/// TikTok's official embed player (tiktok.com/player/v1) in a WebView. Port of
/// RN `TikTokPlayer.tsx`.
///
/// The player is iframed by a tiny wrapper page because its control API is
/// postMessage between parent and iframe: the wrapper relays commands in and
/// the player's events out.
///
/// With [autoplay] off it rests on the video's first frame and the viewer
/// starts it with TikTok's own play button; [onPlaying] says when they do.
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

  /// False once another bubble's video has taken over: pause.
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

class _TikTokPlayerState extends State<TikTokPlayer> {
  late final WebViewController _controller = embedWebViewController(
    html: _wrapperHtml(tiktokPlayerUrl(widget.videoId, autoplay: widget.autoplay)),
    baseUrl: _baseUrl,
    background: ChummePalette.black,
    onMessage: _onMessage,
  );
  bool _ready = false;
  bool _playing = false;

  /// Paused by a voice note, so it picks up again when the note ends.
  bool _pausedForVoice = false;

  void _send(List<String> commands) {
    if (!_ready) return;
    _controller.runJavaScript(commands.map((c) => 'window.ttCommand(${jsonEncode(c)});').join());
  }

  void _onMessage(Map<String, dynamic> data) {
    if (data['type'] == 'onPlayerReady') {
      _ready = true;
      // A voice note may have started while the player was loading.
      if (widget.silenced) _send(['pause', 'mute']);
    } else if (data['type'] == 'onStateChange') {
      final playing = data['value'] == _statePlaying;
      if (playing && !_playing) widget.onPlaying?.call();
      _playing = playing;
      if (data['value'] == _stateEnded) widget.onEnded?.call();
    }
  }

  @override
  void didUpdateWidget(TikTokPlayer old) {
    super.didUpdateWidget(old);
    if (old.active && !widget.active && _playing) _send(['pause']);
    if (old.silenced != widget.silenced) {
      if (widget.silenced) {
        _pausedForVoice = _playing || widget.autoplay;
        _send(['pause', 'mute']);
      } else {
        _send(['unMute', if (_pausedForVoice && widget.active) 'play']);
        _pausedForVoice = false;
      }
    }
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
  window.addEventListener('message', function (event) {
    var data = event.data;
    if (!data || !data['x-tiktok-player'] || !window.$bridgeName) return;
    window.$bridgeName.postMessage(JSON.stringify({ type: data.type, value: data.value }));
  });
</script>
</body>
</html>''';
