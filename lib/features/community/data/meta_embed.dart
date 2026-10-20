/// Instagram and Facebook links in chat bubbles. Port of RN
/// `modules/community/utils/metaEmbed.ts`.
///
/// Instagram goes through Meta's oEmbed endpoint, which returns only embed
/// markup: no title, thumbnail or author (removed 2025-11-03). Facebook skips
/// oEmbed: its answer needs the Facebook JS SDK, which stays hidden in a
/// WebView with no real origin, so Facebook uses the plugin iframe the SDK
/// would have inserted (facebook.com/plugins/video.php).
///
/// Nothing here fetches og tags, video files or thumbnails, and nothing is
/// kept beyond a per-session in-memory map: Instagram's oEmbed terms allow the
/// response only for showing the embed. Tokenless since Meta's 2026-06-15
/// change (1,000 requests per endpoint per hour); the Graph host is fixed.
library;

import 'dart:math' as math;

import 'package:dio/dio.dart';

enum MetaPlatform { instagram, facebook }

class MetaLink {
  const MetaLink({
    required this.platform,
    required this.isReel,
    required this.isVideo,
    required this.canonicalUrl,
    required this.label,
    required this.isShortLink,
  });

  final MetaPlatform platform;

  /// Reels play portrait; everything else is a wide video.
  final bool isReel;

  /// An Instagram /p/ post may be a photo, so it gets no "play" affordance.
  final bool isVideo;

  /// Tracking-free URL handed to oEmbed and to "open in app".
  final String canonicalUrl;

  /// Source label under the card, e.g. "Instagram Reel".
  final String label;

  /// `/share/…` and fb.watch links redirect to the real video.
  final bool isShortLink;

  @override
  bool operator ==(Object other) => other is MetaLink && other.canonicalUrl == canonicalUrl;

  @override
  int get hashCode => canonicalUrl.hashCode;
}

const _igCode = '[A-Za-z0-9_-]{5,}';

// `/share/reel/<code>` carries a share code, not a shortcode, so "share" must
// not be read as a username. Those links stay plain text.
final _instagram = RegExp(
  '^https?://(?:www\\.)?instagram\\.com/(?:(?!share/)[A-Za-z0-9._]+/)?(p|reels?|tv)/($_igCode)/?(?:[?#].*)?\$',
  caseSensitive: false,
);

const _fbHost = '(?:(?:www|m|web|mbasic)\\.)?facebook\\.com';
const _fbId = '\\d{5,}';
const _fbCode = '[A-Za-z0-9_-]{5,}';

final _fbReel = RegExp('^https?://$_fbHost/reel/($_fbId)/?(?:[?#].*)?\$', caseSensitive: false);
final _fbWatch = RegExp(
  '^https?://$_fbHost/(?:watch/?|video\\.php)\\?(?:[^#]*&)?v=($_fbId)(?:[&#].*)?\$',
  caseSensitive: false,
);
final _fbPageVideo = RegExp(
  '^https?://$_fbHost/(?:[^/?#]+/)+videos/(?:[^/?#]+/)?($_fbId)/?(?:[?#].*)?\$',
  caseSensitive: false,
);
final _fbShare = RegExp(
  '^https?://$_fbHost/share/([vr])/($_fbCode)/?(?:[?#].*)?\$',
  caseSensitive: false,
);
final _fbWatchShort = RegExp(
  '^https?://fb\\.watch/($_fbCode)/?(?:[?#].*)?\$',
  caseSensitive: false,
);

MetaLink? _parseInstagram(String url) {
  final match = _instagram.firstMatch(url);
  if (match == null) return null;
  final kind = match[1]!.toLowerCase();
  final isReel = kind == 'reel' || kind == 'reels';
  final isTv = kind == 'tv';
  // Rebuilt from the shortcode, so igsh/utm tracking never reaches Meta.
  final path = isReel ? 'reel' : (isTv ? 'tv' : 'p');
  return MetaLink(
    platform: MetaPlatform.instagram,
    isReel: isReel,
    isVideo: isReel || isTv,
    canonicalUrl: 'https://www.instagram.com/$path/${match[2]}/',
    label: isReel ? 'Instagram Reel' : (isTv ? 'Instagram video' : 'Instagram post'),
    isShortLink: false,
  );
}

MetaLink? _parseFacebook(String url) {
  if (_fbReel.firstMatch(url) case final reel?) {
    return MetaLink(
      platform: MetaPlatform.facebook,
      isReel: true,
      isVideo: true,
      canonicalUrl: 'https://www.facebook.com/reel/${reel[1]}',
      label: 'Facebook Reel',
      isShortLink: false,
    );
  }
  if ((_fbWatch.firstMatch(url) ?? _fbPageVideo.firstMatch(url)) case final video?) {
    return MetaLink(
      platform: MetaPlatform.facebook,
      isReel: false,
      isVideo: true,
      canonicalUrl: 'https://www.facebook.com/watch/?v=${video[1]}',
      label: 'Facebook video',
      isShortLink: false,
    );
  }
  if (_fbShare.firstMatch(url) case final share?) {
    final kind = share[1]!.toLowerCase();
    final isReel = kind == 'r';
    return MetaLink(
      platform: MetaPlatform.facebook,
      isReel: isReel,
      isVideo: true,
      canonicalUrl: 'https://www.facebook.com/share/$kind/${share[2]}/',
      label: isReel ? 'Facebook Reel' : 'Facebook video',
      isShortLink: true,
    );
  }
  if (_fbWatchShort.firstMatch(url) case final short?) {
    return MetaLink(
      platform: MetaPlatform.facebook,
      isReel: false,
      isVideo: true,
      canonicalUrl: 'https://fb.watch/${short[1]}/',
      label: 'Facebook video',
      isShortLink: true,
    );
  }
  return null;
}

/// Null for anything that isn't an Instagram or Facebook video/post link.
MetaLink? parseMetaLink(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return null;
  return _parseInstagram(trimmed) ?? _parseFacebook(trimmed);
}

enum MetaEmbedFailure { unavailable, rateLimited, offline }

/// Either the embed markup, or why there's none.
typedef MetaEmbedResult = ({String? html, MetaEmbedFailure? failure});

const _graphHost = 'https://graph.facebook.com';
const _instagramOembedVersion = 'v25.0';

/// Instagram accepts 320-658 for maxwidth.
int _clampWidth(double maxWidth) => maxWidth.clamp(320, 658).round();

/// Graph error codes for throttling.
const _rateLimitCodes = {4, 17, 32, 613};

/// Facebook's video plugin iframe. Reels 9:16, everything else 16:9.
String facebookPluginHtml(MetaLink link, double maxWidth) {
  final width = _clampWidth(maxWidth);
  final height = (link.isReel ? width * 16 / 9 : width * 9 / 16).round();
  final src = Uri.https('www.facebook.com', '/plugins/video.php', {
    'href': link.canonicalUrl,
    'show_text': 'false',
    'width': '$width',
    'height': '$height',
    't': '0',
  });
  return '<iframe src="$src" width="$width" height="$height" '
      'style="border:none;overflow:hidden;display:block" scrolling="no" frameborder="0" '
      'allowfullscreen="true" '
      'allow="autoplay; clipboard-write; encrypted-media; picture-in-picture; web-share"></iframe>';
}

/// Sent when following a Facebook share link. Meta's Automated Data Collection
/// Terms ask for an identifiable agent, and it's also the one Facebook answers
/// with a plain redirect (a browser agent gets the share page itself).
const _shareResolverUserAgent = 'Chumme/1.0 (link preview)';

final Dio _metaDio = Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 6),
    receiveTimeout: const Duration(seconds: 6),
    validateStatus: (_) => true,
  ),
);

// Per session and in memory only; failures aren't kept.
final _embedCache = <String, String>{};
final _embedInFlight = <String, Future<MetaEmbedResult>>{};
final _resolvedShareLinks = <String, MetaLink?>{};
final _shareInFlight = <String, Future<(MetaLink?, bool)>>{};

/// The video a Facebook redirect landed on: the URL itself, or, from a login
/// page, its `next` parameter.
MetaLink? facebookLinkFromRedirect(String finalUrl) {
  final direct = _parseFacebook(finalUrl);
  if (direct != null && !direct.isShortLink) return direct;
  final next = RegExp(r'[?&]next=([^&#]+)').firstMatch(finalUrl);
  if (next == null) return null;
  try {
    final inner = _parseFacebook(Uri.decodeComponent(next[1]!));
    return inner != null && !inner.isShortLink ? inner : null;
  } catch (_) {
    return null;
  }
}

/// Follows a share link to its reel or video (the plugin can't play a share
/// URL). HEAD, so only the redirect chain is fetched. Returns the link (or
/// null if it led nowhere) and whether the request went through at all.
Future<(MetaLink?, bool)> _resolveFacebookShortLink(MetaLink link) {
  final key = link.canonicalUrl;
  if (_resolvedShareLinks.containsKey(key)) return Future.value((_resolvedShareLinks[key], true));
  return _shareInFlight[key] ??= () async {
    try {
      final res = await _metaDio.head<void>(
        link.canonicalUrl,
        options: Options(headers: {'User-Agent': _shareResolverUserAgent}),
      );
      final resolved = facebookLinkFromRedirect(res.realUri.toString());
      _resolvedShareLinks[key] = resolved;
      return (resolved, true);
    } catch (_) {
      return (null, false);
    } finally {
      _shareInFlight.remove(key)?.ignore(); // the future being completed here
    }
  }();
}

/// The embed markup for a link: Meta's oEmbed answer for Instagram, the plugin
/// iframe for Facebook (no request, except to resolve a share link). Never
/// throws. A bad Facebook link only fails inside the WebView, which is why the
/// card has a render timeout.
Future<MetaEmbedResult> fetchMetaEmbed(MetaLink link, double maxWidth) async {
  if (link.platform == MetaPlatform.facebook) {
    if (!link.isShortLink) return (html: facebookPluginHtml(link, maxWidth), failure: null);
    final (resolved, reached) = await _resolveFacebookShortLink(link);
    if (!reached) return (html: null, failure: MetaEmbedFailure.offline);
    if (resolved == null) return (html: null, failure: MetaEmbedFailure.unavailable);
    return (html: facebookPluginHtml(resolved, maxWidth), failure: null);
  }

  final key = '${link.canonicalUrl}|${maxWidth.round()}';
  final cached = _embedCache[key];
  if (cached != null) return (html: cached, failure: null);

  return _embedInFlight[key] ??= () async {
    try {
      final res = await _metaDio.get<Object>(
        '$_graphHost/$_instagramOembedVersion/instagram_oembed',
        queryParameters: {
          'url': link.canonicalUrl,
          // The embed script is loaded once by our wrapper page.
          'omitscript': 'true',
          'maxwidth': '${_clampWidth(maxWidth)}',
        },
      );
      final data = res.data;
      if (res.statusCode != 200) {
        if (res.statusCode == 429) return (html: null, failure: MetaEmbedFailure.rateLimited);
        final error = data is Map ? data['error'] : null;
        final code = error is Map ? error['code'] : null;
        // Branch on the code only: the message text is localised to the IP.
        if (code is int && _rateLimitCodes.contains(code)) {
          return (html: null, failure: MetaEmbedFailure.rateLimited);
        }
        // 400: private, deleted, age-restricted, embedding off, or a Story.
        return (html: null, failure: MetaEmbedFailure.unavailable);
      }
      final html = data is Map && data['html'] is String ? data['html'] as String : '';
      if (html.isEmpty) return (html: null, failure: MetaEmbedFailure.unavailable);
      _embedCache[key] = html;
      return (html: html, failure: null);
    } catch (_) {
      return (html: null, failure: MetaEmbedFailure.offline);
    } finally {
      _embedInFlight.remove(key)?.ignore(); // the future being completed here
    }
  }();
}

/// Width Meta's embed is asked for and laid out at. Instagram's embed won't go
/// below 326px, wider than a chat bubble, so the card scales it down.
const double metaNaturalWidth = 326;

double metaScale(double width) => math.min(1, width / metaNaturalWidth);
