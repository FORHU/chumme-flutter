import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../ds/tokens.dart';
import '../../data/meta_embed.dart';
import '../inline_autoplay.dart';
import 'embed_web_view.dart';

/// Meta's own embed in a WebView: Instagram's embed.js, or the video player of
/// Facebook's JavaScript SDK. Port of RN `MetaEmbedPlayer.tsx`.
///
/// Shown exactly as Meta delivers it; the wrapper only loads Meta's script,
/// reports render state and height, and for Facebook relays play and pause
/// through the SDK's player API. "Rendered" means the post is showing:
/// Instagram inserts its iframe while still on a white "View on Instagram"
/// shell and says it's done with a MOUNTED message; Facebook's SDK announces a
/// ready player, and never does for a video it can't embed. Heights before that
/// belong to the fallback markup and are dropped.
class MetaEmbedView extends StatefulWidget {
  const MetaEmbedView({
    super.key,
    required this.platform,
    required this.html,
    required this.onRendered,
    required this.onHeight,
    required this.onFailed,
    this.active = false,
    this.onPlaying,
    this.onEnded,
  });

  final MetaPlatform platform;

  /// Meta's embed markup (Instagram's oEmbed is requested with omitscript),
  /// injected unmodified.
  final String html;
  final VoidCallback onRendered;

  /// Content height in CSS px, so the card can size the frame.
  final ValueChanged<double> onHeight;
  final VoidCallback onFailed;

  /// Facebook only: whether this is the video that should be playing. Starts
  /// it, and pauses it once another takes over or it's scrolled away.
  /// Instagram's embed can't be controlled.
  final bool active;

  /// The viewer started it with Facebook's own play button.
  final VoidCallback? onPlaying;
  final VoidCallback? onEnded;

  @override
  State<MetaEmbedView> createState() => _MetaEmbedViewState();
}

/// The page the Facebook player sits on. Its SDK won't show in a page with no
/// origin, and this is ours: never claim one of Meta's.
const _ownOrigin = 'https://mychumme.com/';

class _MetaEmbedViewState extends State<MetaEmbedView> with PausesInBackground {
  late final WebViewController _controller = embedWebViewController(
    html: _wrapperHtml(widget.platform, widget.html),
    baseUrl: widget.platform == MetaPlatform.facebook ? _ownOrigin : null,
    background: ChummePalette.transparent,
    onMessage: _onMessage,
    onFailed: () {
      if (mounted) widget.onFailed();
    },
  );

  bool _ready = false;
  bool _playing = false;
  bool _pausedForBackground = false;

  /// Told to play by [_start] rather than by the viewer.
  bool _startedByUs = false;

  void _onMessage(Map<String, dynamic> data) {
    if (!mounted) return;
    final value = data['value'];
    switch (data['type']) {
      case 'rendered':
        _ready = true;
        widget.onRendered();
        if (widget.active) _start();
      case 'height' when value is num && value > 0:
        widget.onHeight(value.toDouble());
      case 'playing':
        _playing = true;
        if (!_startedByUs) {
          widget.onPlaying?.call();
        } else if (!widget.active) {
          // Scrolled away while it was still loading.
          _command('pause');
        }
      case 'paused':
        _playing = false;
        _startedByUs = false;
      case 'ended':
        _playing = false;
        _startedByUs = false;
        widget.onEnded?.call();
    }
  }

  void _command(String name) {
    if (!_ready || widget.platform != MetaPlatform.facebook) return;
    _controller.runJavaScript("window.fbCommand('$name');");
  }

  void _start() {
    if (!_ready || _playing) return;
    _startedByUs = true;
    _command('play');
  }

  @override
  void onBackground() {
    _pausedForBackground = _playing;
    _command('pause');
  }

  @override
  void onForeground() {
    if (_pausedForBackground && widget.active) _start();
    _pausedForBackground = false;
  }

  @override
  void didUpdateWidget(MetaEmbedView old) {
    super.didUpdateWidget(old);
    if (old.active == widget.active) return;
    if (widget.active) {
      _start();
    } else {
      _command('pause');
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

String _wrapperHtml(MetaPlatform platform, String html) {
  final instagram = platform == MetaPlatform.instagram;
  final script = instagram
      ? '<script async src="https://www.instagram.com/embed.js" '
            'onload="window.instgrm && window.instgrm.Embeds.process()"></script>'
      : '<script async src="https://connect.facebook.net/en_US/sdk.js"></script>';
  final renderedWhen = instagram
      ? '''
    window.addEventListener('message', function (event) {
      if (event.origin !== 'https://www.instagram.com') return;
      var data = event.data;
      if (typeof data === 'string') { try { data = JSON.parse(data); } catch (e) { return; } }
      // MOUNTED lands just before embed.js resizes the iframe to its real height.
      if (data && data.type === 'MOUNTED') setTimeout(markRendered, 150);
    });'''
      : '''
    var player;
    window.fbCommand = function (name) {
      if (!player) return;
      if (name === 'play') player.unmute();
      player[name]();
    };
    window.fbAsyncInit = function () {
      FB.Event.subscribe('xfbml.ready', function (msg) {
        if (msg.type !== 'video' || player) return;
        player = msg.instance;
        player.subscribe('startedPlaying', function () { post('playing'); });
        player.subscribe('paused', function () { post('paused'); });
        player.subscribe('finishedPlaying', function () { post('ended'); });
        markRendered();
      });
      FB.init({ xfbml: true, version: 'v25.0' });
    };''';

  return '''
<!doctype html>
<html>
<head>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
  html, body { margin: 0; padding: 0; background: transparent; }
</style>
</head>
<body>
$html
<script>
  (function () {
    var rendered = false;
    var lastHeight = 0;
    function post(type, value) {
      if (window.$bridgeName) {
        window.$bridgeName.postMessage(JSON.stringify({ type: type, value: value }));
      }
    }
    function report() {
      if (!rendered) return;
      var height = Math.ceil(document.body.scrollHeight);
      if (height && height !== lastHeight) { lastHeight = height; post('height', height); }
    }
    function markRendered() {
      if (rendered) return;
      rendered = true;
      report();
      post('rendered');
    }
    $renderedWhen
    new MutationObserver(report).observe(document.body, {
      childList: true, subtree: true, attributes: true
    });
    if (window.ResizeObserver) new ResizeObserver(report).observe(document.body);
    window.addEventListener('load', report);
  })();
</script>
$script
</body>
</html>''';
}
