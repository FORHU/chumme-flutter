import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../ds/tokens.dart';
import '../../data/meta_embed.dart';
import 'embed_web_view.dart';

/// Meta's own embed in a WebView: Instagram's embed.js, or Facebook's video
/// plugin iframe. Port of RN `MetaEmbedPlayer.tsx`.
///
/// Shown exactly as Meta delivers it; the wrapper only loads Meta's script and
/// reports render state and height. "Rendered" means the post is showing:
/// Instagram inserts its iframe while still on a white "View on Instagram"
/// shell and says it's done with a MOUNTED message; Facebook's iframe is done
/// on load. Heights before that belong to the fallback markup and are dropped.
class MetaEmbedView extends StatefulWidget {
  const MetaEmbedView({
    super.key,
    required this.platform,
    required this.html,
    required this.onRendered,
    required this.onHeight,
    required this.onFailed,
  });

  final MetaPlatform platform;

  /// Meta's oEmbed `html` (requested with omitscript), injected unmodified.
  final String html;
  final VoidCallback onRendered;

  /// Content height in CSS px, so the card can size the frame.
  final ValueChanged<double> onHeight;
  final VoidCallback onFailed;

  @override
  State<MetaEmbedView> createState() => _MetaEmbedViewState();
}

class _MetaEmbedViewState extends State<MetaEmbedView> {
  // No base URL, as in RN: claiming a Meta origin is something to clear with
  // legal first.
  late final WebViewController _controller = embedWebViewController(
    html: _wrapperHtml(widget.platform, widget.html),
    background: ChummePalette.transparent,
    onMessage: (data) {
      if (!mounted) return;
      if (data['type'] == 'rendered') {
        widget.onRendered();
      } else if (data['type'] == 'height' && data['value'] is num && (data['value'] as num) > 0) {
        widget.onHeight((data['value'] as num).toDouble());
      }
    },
    onFailed: () {
      if (mounted) widget.onFailed();
    },
  );

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);
}

String _wrapperHtml(MetaPlatform platform, String html) {
  final instagram = platform == MetaPlatform.instagram;
  final script = instagram
      ? '<script async src="https://www.instagram.com/embed.js" '
            'onload="window.instgrm && window.instgrm.Embeds.process()"></script>'
      : ''; // Facebook's markup is already the plugin iframe.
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
    var frame = document.querySelector('iframe');
    if (frame) frame.addEventListener('load', markRendered);''';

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
$script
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
</body>
</html>''';
}
