import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../ds/tokens.dart';
import '../../data/meta_embed.dart';
import '../inline_autoplay.dart';
import 'embed_web_view.dart';

/// Meta's own embed in a WebView. Instagram video pages expose a video element
/// directly. Other posts use embed.js, and Facebook videos use Meta's JS SDK.
class MetaEmbedView extends StatefulWidget {
  MetaEmbedView({
    super.key,
    required this.link,
    this.html,
    required this.onRendered,
    required this.onHeight,
    required this.onFailed,
    this.active = false,
    this.onPlaying,
    this.onEnded,
  }) : assert(html != null || link.instagramVideoEmbed != null);

  final MetaLink link;

  /// Meta's embed markup (Instagram's oEmbed is requested with omitscript),
  /// injected unmodified.
  final String? html;
  final VoidCallback onRendered;

  /// Content height in CSS px, so the card can size the frame.
  final ValueChanged<double> onHeight;
  final VoidCallback onFailed;

  /// Whether this video should play. Pauses once another takes over.
  final bool active;

  /// The viewer used the embed's own play button.
  final VoidCallback? onPlaying;
  final VoidCallback? onEnded;

  @override
  State<MetaEmbedView> createState() => _MetaEmbedViewState();
}

/// The page the Facebook player sits on. Its SDK won't show in a page with no
/// origin, and this is ours: never claim one of Meta's.
const _ownOrigin = 'https://mychumme.com/';

class _MetaEmbedViewState extends State<MetaEmbedView> with PausesInBackground {
  late final _videoUrl = widget.link.instagramVideoEmbed;
  late final WebViewController _controller = embedWebViewController(
    html: _videoUrl == null ? _wrapperHtml(widget.link.platform, widget.html!) : null,
    baseUrl: widget.link.platform == MetaPlatform.facebook ? _ownOrigin : null,
    embedUrl: _videoUrl,
    onPageReady: _videoUrl == null ? null : _connectInstagram,
    background: ChummePalette.transparent,
    onMessage: _onMessage,
    onFailed: () {
      if (mounted) widget.onFailed();
    },
  );

  bool _ready = false;
  bool _playing = false;
  bool _background = false;
  bool _resumeOnForeground = false;

  /// Told to play by [_start] rather than by the viewer.
  bool _startedByUs = false;

  Future<void> _connectInstagram() async {
    if (!mounted) return;
    try {
      await _controller.runJavaScript(_instagramPlayer);
    } catch (_) {
      if (mounted) widget.onFailed();
    }
  }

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
        if (_background || (_startedByUs && !widget.active)) {
          // Scrolled away while it was still loading.
          _command('pause');
        } else if (!_startedByUs) {
          widget.onPlaying?.call();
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
    if (!_ready || !widget.link.isVideo) return;
    final command = _videoUrl == null ? 'fbCommand' : 'instagramCommand';
    _controller.runJavaScript("window.$command('$name');");
  }

  void _start() {
    if (!_ready || _playing) return;
    if (_background) {
      _resumeOnForeground = true;
      return;
    }
    _startedByUs = true;
    _command('play');
  }

  @override
  void onBackground() {
    _background = true;
    _resumeOnForeground = _playing || _startedByUs;
    _command('pause');
  }

  @override
  void onForeground() {
    _background = false;
    if (_resumeOnForeground && widget.active) _start();
    _resumeOnForeground = false;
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

// Use the public embed page as the main document. A wrapper cannot play or
// pause the video inside Instagram's cross-origin iframe. Leave Instagram's
// controls and attribution intact, including when the browser declines play().
const _instagramPlayer =
    '''
(function () {
  if (window.instagramCommand) return;
  var viewport = document.querySelector('meta[name="viewport"]');
  if (!viewport) {
    viewport = document.createElement('meta');
    viewport.name = 'viewport';
    document.head.appendChild(viewport);
  }
  viewport.content = 'width=device-width,initial-scale=1';
  function post(type, value) {
    window.$bridgeName.postMessage(JSON.stringify({type: type, value: value}));
  }
  var embed = document.querySelector('.Embed') || document.body;
  var lastHeight = 0;
  function report() {
    var height = Math.ceil(embed.getBoundingClientRect().height);
    if (height && height !== lastHeight) {
      lastHeight = height;
      post('height', height);
    }
  }
  if (window.ResizeObserver) new ResizeObserver(report).observe(embed);
  report();
  function connect() {
    var video = embed.querySelector('video');
    if (!video) return false;
    video.playsInline = true;
    video.addEventListener('playing', function () { post('playing'); });
    video.addEventListener('pause', function () { post('paused'); });
    video.addEventListener('ended', function () { post('ended'); });
    window.instagramCommand = function (name) {
      if (name === 'pause') video.pause();
      else video.play().catch(function () { post('paused'); });
    };
    report();
    post('rendered');
    return true;
  }
  // The player may be mounted after the document's load event.
  if (!connect()) {
    var observer = new MutationObserver(function () {
      if (connect()) observer.disconnect();
    });
    observer.observe(embed, {childList: true, subtree: true});
  }
})();
''';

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
