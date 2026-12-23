import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../../../core/logging/logger.dart';

/// Opens [url] in its own app (YouTube, TikTok, Instagram…) or the browser.
/// Nothing registered for it: stay put.
Future<void> openExternally(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    Log.warn('[LinkPreview] Could not open $url: $e');
  }
}

/// Name of the JS channel the wrapper pages post to; RN's
/// `window.ReactNativeWebView`.
const bridgeName = 'ChummeBridge';

/// A WebView for a platform's embed, either directly or in a wrapper page.
///
/// The wrapper and the platform's own subframes load in place; anything that
/// tries to replace the page (a "Watch on TikTok" or "View on Instagram"
/// link) opens in the app or browser instead of navigating the bubble.
/// Messages the page posts to [bridgeName] arrive as decoded JSON maps.
WebViewController embedWebViewController({
  String? html,
  String? baseUrl,
  Uri? embedUrl,
  VoidCallback? onPageReady,
  required Color background,
  required void Function(Map<String, dynamic> message) onMessage,
  VoidCallback? onFailed,
}) {
  assert((html == null) != (embedUrl == null));
  final params = WebViewPlatform.instance is WebKitWebViewPlatform
      ? WebKitWebViewControllerCreationParams(
          allowsInlineMediaPlayback: true,
          mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
        )
      : const PlatformWebViewControllerCreationParams();
  final controller = WebViewController.fromPlatformCreationParams(params);
  final platform = controller.platform;
  if (platform is AndroidWebViewController) {
    platform.setMediaPlaybackRequiresUserGesture(false);
  }

  var loadingEmbed = embedUrl != null;
  controller
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setBackgroundColor(background)
    ..addJavaScriptChannel(
      bridgeName,
      onMessageReceived: (message) {
        try {
          final data = jsonDecode(message.message);
          if (data is Map<String, dynamic>) onMessage(data);
        } catch (_) {
          // Not ours.
        }
      },
    )
    ..setNavigationDelegate(
      NavigationDelegate(
        onPageFinished: onPageReady == null
            ? null
            : (url) {
                if (url != embedUrl.toString()) return;
                loadingEmbed = false;
                onPageReady();
              },
        onNavigationRequest: (request) {
          final url = request.url;
          if (!request.isMainFrame ||
              url == 'about:blank' ||
              url == embedUrl?.toString() ||
              url.startsWith('data:') ||
              (baseUrl != null && url == baseUrl)) {
            return NavigationDecision.navigate;
          }
          // A redirect (e.g. a login page) while loading a preview shouldn't
          // switch apps just because the viewer scrolled past the post.
          if (loadingEmbed) {
            onFailed?.call();
          } else {
            openExternally(url);
          }
          return NavigationDecision.prevent;
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame ?? false) onFailed?.call();
        },
      ),
    );
  if (embedUrl != null) {
    controller.loadRequest(embedUrl);
  } else {
    controller.loadHtmlString(html!, baseUrl: baseUrl);
  }
  return controller;
}
