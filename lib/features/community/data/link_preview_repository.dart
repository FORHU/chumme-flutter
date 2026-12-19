import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/external_http.dart';
import 'link_preview.dart';
import 'meta_embed.dart';
import 'web_preview.dart';

final linkPreviewRepositoryProvider = Provider(
  (ref) => LinkPreviewRepository(ref.watch(externalDioProvider)),
);

enum MetaEmbedFailure { unavailable, rateLimited, offline }

/// Either the embed markup, or why there's none.
typedef MetaEmbedResult = ({String? html, MetaEmbedFailure? failure});

/// The network half of chat link previews (RN `utils/linkPreview.ts` and
/// `utils/metaEmbed.ts`): each platform's public oEmbed endpoint, plus HEAD
/// requests that follow share-link redirects. No keys, no backend.
///
/// Nothing here throws, and nothing is cached here: the providers in
/// `providers/link_previews.dart` cache and de-duplicate per link.
class LinkPreviewRepository {
  LinkPreviewRepository(this._dio);

  final Dio _dio;

  /// Title and channel, or null when YouTube couldn't be reached (so a later
  /// build retries). Normalised to a watch URL so youtu.be and /shorts agree.
  Future<YouTubePreview?> youtube(String videoId) async {
    try {
      final res = await _dio.get<Object?>(
        'https://www.youtube.com/oembed',
        queryParameters: {'format': 'json', 'url': 'https://www.youtube.com/watch?v=$videoId'},
      );
      final json = _json(res.data);
      if (res.statusCode != 200 || json is! Map) return const YouTubePreview();
      return YouTubePreview(title: _string(json['title']), author: _string(json['author_name']));
    } catch (_) {
      return null;
    }
  }

  /// Some sites serve an empty shell, or nothing, to unknown clients.
  static const _browserUserAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36';

  /// A share card for any web page: its Open Graph tags, read from the page
  /// after redirects. A page that answers but isn't HTML (or says nothing
  /// about itself) still gets a bare card with its host; null only when the
  /// page couldn't be reached, so a later build retries.
  Future<WebPreview?> web(String url) async {
    final Response<String> res;
    try {
      res = await _dio.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          headers: {
            'Accept': 'text/html,application/xhtml+xml',
            // Facebook answers the browser agent with a 400.
            'User-Agent': isFacebookUrl(url) ? _ownUserAgent : _browserUserAgent,
          },
        ),
      );
    } catch (_) {
      return null;
    }
    final pageUrl = res.realUri.hasScheme ? res.realUri : Uri.parse(url);
    final type = res.headers.value('content-type') ?? 'text/html';
    final html = res.data;
    if (res.statusCode != 200 || html == null || !type.contains('html')) {
      return WebPreview(url: url, host: hostOf(pageUrl.toString()));
    }
    return parseWebPreview(url: url, pageUrl: pageUrl, html: html);
  }

  /// Video id (or photo-post flag), caption, author and thumbnail, expanding
  /// a share link first.
  Future<TikTokPreview> tiktok(String url) async {
    var videoId = parseTikTokId(url);
    var isPhoto = isTikTokPhoto(url);
    var canonicalUrl = url;
    try {
      if (videoId == null && isTikTokShortLink(url)) {
        final expanded = await _followRedirect(url);
        if (expanded != null) {
          // Share tracking (`_r`, `_t`) stays behind.
          final clean = Uri.parse(expanded).replace(queryParameters: const {}).toString();
          canonicalUrl = clean.endsWith('?') ? clean.substring(0, clean.length - 1) : clean;
          videoId = parseTikTokId(canonicalUrl);
          isPhoto = videoId == null && isTikTokPhoto(canonicalUrl);
        }
      }
      final res = await _dio.get<Object?>(
        'https://www.tiktok.com/oembed',
        queryParameters: {'url': canonicalUrl},
      );
      final json = _json(res.data);
      if (res.statusCode == 200 && json is Map) {
        // A photo post's id isn't something the video player can play.
        if (!isPhoto) {
          videoId ??=
              _string(json['embed_product_id']) ??
              RegExp(r'data-video-id="(\d+)"').firstMatch(_string(json['html']) ?? '')?[1];
        }
        return TikTokPreview(
          videoId: videoId,
          isPhoto: isPhoto,
          title: _string(json['title']),
          author: _string(json['author_name']),
          thumbnailUrl: _string(json['thumbnail_url']),
        );
      }
    } catch (_) {
      // Offline or timed out: fall through with what the URL itself says.
    }
    return TikTokPreview(videoId: videoId, isPhoto: isPhoto);
  }

  static const _graphOembed = 'https://graph.facebook.com/v25.0/instagram_oembed';

  /// Graph error codes for throttling.
  static const _rateLimitCodes = {4, 17, 32, 613};

  /// Meta's oEmbed answer for Instagram, the plugin iframe for Facebook (no
  /// request, except to resolve a share link). A bad Facebook link only fails
  /// inside the WebView, which is why the card has a render timeout.
  Future<MetaEmbedResult> metaEmbed(MetaLink link, double maxWidth) async {
    if (link.platform == MetaPlatform.facebook) {
      var target = link;
      if (link.isShortLink) {
        final (resolved, reached) = await _resolveFacebookShortLink(link);
        if (!reached) return (html: null, failure: MetaEmbedFailure.offline);
        if (resolved == null) return (html: null, failure: MetaEmbedFailure.unavailable);
        target = resolved;
      }
      return (html: facebookPluginHtml(target, maxWidth), failure: null);
    }

    try {
      final res = await _dio.get<Object?>(
        _graphOembed,
        queryParameters: {
          'url': link.canonicalUrl,
          // The embed script is loaded once by our wrapper page.
          'omitscript': 'true',
          // The caption makes the card several screens tall; the bubble has
          // the sender's own text.
          'hidecaption': 'true',
          'maxwidth': '${clampEmbedWidth(maxWidth)}',
        },
      );
      final data = _json(res.data);
      if (res.statusCode == 200) {
        final html = data is Map ? _string(data['html']) : null;
        return html == null
            ? (html: null, failure: MetaEmbedFailure.unavailable)
            : (html: html, failure: null);
      }
      if (res.statusCode == 429) return (html: null, failure: MetaEmbedFailure.rateLimited);
      // Branch on the code only: the message text is localised to the IP.
      final error = data is Map ? data['error'] : null;
      final code = error is Map ? error['code'] : null;
      if (code is int && _rateLimitCodes.contains(code)) {
        return (html: null, failure: MetaEmbedFailure.rateLimited);
      }
      // 400: private, deleted, age-restricted, embedding off, or a Story.
      return (html: null, failure: MetaEmbedFailure.unavailable);
    } catch (_) {
      return (html: null, failure: MetaEmbedFailure.offline);
    }
  }

  /// Sent when reading a Facebook page or following a share link. Meta's Automated Data
  /// Collection Terms ask for an identifiable agent, and it's also the one
  /// Facebook answers with a plain redirect.
  static const _ownUserAgent = 'Chumme/1.0 (link preview)';

  /// The reel or video a share link stands for (the plugin can't play a
  /// share URL), and whether the request went through at all.
  Future<(MetaLink?, bool)> _resolveFacebookShortLink(MetaLink link) async {
    final landed = await _followRedirect(
      link.canonicalUrl,
      headers: const {'User-Agent': _ownUserAgent},
    );
    if (landed == null) return (null, false);
    return (facebookLinkFromRedirect(landed), true);
  }

  /// Where a share link lands. HEAD, so only the redirect chain is fetched,
  /// never the page. Null when the request didn't go through.
  Future<String?> _followRedirect(String url, {Map<String, String>? headers}) async {
    try {
      final res = await _dio.head<void>(url, options: Options(headers: headers));
      return res.realUri.toString();
    } catch (_) {
      return null;
    }
  }

  /// The decoded body. Dio only parses JSON for a JSON content type, and
  /// Graph answers phones with another, so a string body is decoded here.
  static Object? _json(Object? data) {
    if (data is! String) return data;
    try {
      return jsonDecode(data);
    } catch (_) {
      return null;
    }
  }

  static String? _string(Object? value) => value is String && value.isNotEmpty ? value : null;
}
