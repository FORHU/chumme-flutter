/// URL detection and video preview metadata for chat bubbles. Port of RN
/// `modules/community/utils/linkPreview.ts`.
///
/// YouTube and TikTok resolve from the URL plus each platform's public oEmbed
/// endpoint, neither of which needs a key. The only other request is a HEAD
/// to TikTok's short-link host to expand `vt.tiktok.com`.
///
/// Instagram and Facebook are recognised too (see `meta_embed.dart`).
///
/// Generic Open Graph previews are deliberately not here: fetching arbitrary
/// pasted URLs from every viewer's device leaks their IPs to whatever host was
/// pasted, and shares no cache. That belongs behind chumme-api.
library;

import 'package:dio/dio.dart';

import 'meta_embed.dart';

/// Bare http(s) URLs. Trailing punctuation is trimmed separately.
final _urlPattern = RegExp('https?://[^\\s<>"\'`]+', caseSensitive: false);

/// Punctuation that ends a sentence rather than a link.
const _trailingJunk = '.,!?;:\'"]}';

const _ytId = '[A-Za-z0-9_-]{11}';

final _youtubePatterns = [
  // youtu.be/<id>
  RegExp('^https?://(?:www\\.)?youtu\\.be/($_ytId)(?:[?&#/].*)?\$', caseSensitive: false),
  // youtube.com/watch?…&v=<id>
  RegExp(
    '^https?://(?:[\\w-]+\\.)?youtube\\.com/watch\\?(?:[^#]*&)?v=($_ytId)(?:[&#].*)?\$',
    caseSensitive: false,
  ),
  // youtube.com/{embed,live,v}/<id>
  RegExp(
    '^https?://(?:[\\w-]+\\.)?youtube\\.com/(?:embed|live|v)/($_ytId)(?:[?&#/].*)?\$',
    caseSensitive: false,
  ),
];

/// Kept apart because Shorts are 9:16.
final _youtubeShorts = RegExp(
  '^https?://(?:[\\w-]+\\.)?youtube\\.com/shorts/($_ytId)(?:[?&#/].*)?\$',
  caseSensitive: false,
);

/// TikTok's numeric video id (19 digits today, with headroom).
const _ttId = '\\d{15,22}';

final _tiktokVideoPatterns = [
  RegExp(
    '^https?://(?:[\\w-]+\\.)?tiktok\\.com/@[^/?#]+/video/($_ttId)(?:[?&#/].*)?\$',
    caseSensitive: false,
  ),
  RegExp(
    '^https?://(?:[\\w-]+\\.)?tiktok\\.com/(?:v|embed|embed/v2|player/v1)/($_ttId)(?:\\.html)?(?:[?&#/].*)?\$',
    caseSensitive: false,
  ),
];

/// A photo (slideshow) post. The embed player only plays videos, so these get
/// a card that opens the post in TikTok.
final _tiktokPhotoPattern = RegExp(
  '^https?://(?:[\\w-]+\\.)?tiktok\\.com/@[^/?#]+/photo/($_ttId)(?:[?&#/].*)?\$',
  caseSensitive: false,
);

/// Share links that only redirect to a canonical post URL. `tt.site` is the
/// newer share domain the TikTok app hands out (not in RN yet).
final _tiktokShortPatterns = [
  RegExp(r'^https?://(?:vt|vm)\.tiktok\.com/[A-Za-z0-9]+/?(?:[?#].*)?$', caseSensitive: false),
  RegExp(r'^https?://(?:www\.)?tiktok\.com/t/[A-Za-z0-9]+/?(?:[?#].*)?$', caseSensitive: false),
  RegExp(r'^https?://(?:www\.)?tt\.site/t/[A-Za-z0-9]+/?(?:[?#].*)?$', caseSensitive: false),
];

sealed class MessageSegment {
  const MessageSegment(this.value);
  final String value;
}

class TextSegment extends MessageSegment {
  const TextSegment(super.value);
}

class LinkSegment extends MessageSegment {
  const LinkSegment(super.value);
}

enum VideoPlatform { youtube, tiktok, instagram, facebook }

typedef YouTubeLink = ({String videoId, bool isShort});

class YouTubePreview {
  const YouTubePreview({required this.videoId, required this.url, this.title, this.author});

  final String videoId;

  /// The URL as pasted, for "open externally".
  final String url;
  final String? title;
  final String? author;
}

class TikTokPreview {
  TikTokPreview({
    required this.url,
    this.videoId,
    this.isPhoto = false,
    this.title,
    this.author,
    this.thumbnailUrl,
  });

  /// Null when a short link couldn't be expanded, or for a photo post; the
  /// card can't play then.
  String? videoId;

  /// A photo post: shown, but opened in TikTok rather than played.
  bool isPhoto;
  final String url;
  String? title;
  String? author;
  String? thumbnailUrl;
}

/// Strips sentence punctuation a link picked up from surrounding prose, while
/// keeping a closing paren that belongs to the URL (`wiki_(disambiguation)`).
String trimTrailingPunctuation(String url) {
  var out = url;
  while (out.isNotEmpty) {
    final last = out[out.length - 1];
    if (last == ')') {
      final opens = '('.allMatches(out).length;
      final closes = ')'.allMatches(out).length;
      if (opens >= closes) break; // balanced: part of the link
    } else if (!_trailingJunk.contains(last)) {
      break;
    }
    out = out.substring(0, out.length - 1);
  }
  return out;
}

/// Splits message text into plain runs and link runs, in order.
List<MessageSegment> splitMessageByLinks(String text) {
  final segments = <MessageSegment>[];
  var cursor = 0;
  var searchFrom = 0;
  while (searchFrom < text.length) {
    final match = _urlPattern.allMatches(text, searchFrom).firstOrNull;
    if (match == null) break;
    final url = trimTrailingPunctuation(match[0]!);
    if (url.isEmpty) {
      searchFrom = match.end;
      continue;
    }
    if (match.start > cursor) segments.add(TextSegment(text.substring(cursor, match.start)));
    segments.add(LinkSegment(url));
    // Punctuation we trimmed is scanned again, as text.
    cursor = searchFrom = match.start + url.length;
  }
  if (cursor < text.length) segments.add(TextSegment(text.substring(cursor)));
  return segments;
}

/// The video id and whether it's a (portrait) Short, or null for anything
/// that isn't a YouTube video URL. Host-anchored, so an id-shaped fragment of
/// an unrelated link never matches.
YouTubeLink? parseYouTubeLink(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return null;
  final short = _youtubeShorts.firstMatch(trimmed);
  if (short != null) return (videoId: short[1]!, isShort: true);
  for (final pattern in _youtubePatterns) {
    final match = pattern.firstMatch(trimmed);
    if (match != null) return (videoId: match[1]!, isShort: false);
  }
  return null;
}

/// The numeric video id when it's in the URL itself; null for share links.
String? parseTikTokId(String url) {
  final trimmed = url.trim();
  for (final pattern in _tiktokVideoPatterns) {
    final match = pattern.firstMatch(trimmed);
    if (match != null) return match[1];
  }
  return null;
}

bool isTikTokShortLink(String url) => _tiktokShortPatterns.any((p) => p.hasMatch(url.trim()));

bool isTikTokPhoto(String url) => _tiktokPhotoPattern.hasMatch(url.trim());

/// Which inline preview can handle this URL, if any.
VideoPlatform? videoPlatformOf(String url) {
  if (parseYouTubeLink(url) != null) return VideoPlatform.youtube;
  if (parseTikTokId(url) != null || isTikTokShortLink(url) || isTikTokPhoto(url)) {
    return VideoPlatform.tiktok;
  }
  return switch (parseMetaLink(url)?.platform) {
    MetaPlatform.instagram => VideoPlatform.instagram,
    MetaPlatform.facebook => VideoPlatform.facebook,
    null => null,
  };
}

/// The first link in the message that gets a preview card, if any.
String? findPreviewableLink(String text) {
  for (final segment in splitMessageByLinks(text)) {
    if (segment is LinkSegment && videoPlatformOf(segment.value) != null) return segment.value;
  }
  return null;
}

/// `preferred` is true 16:9 but 404s on older uploads; `fallback` always exists.
({String preferred, String fallback}) youtubeThumbnailUrls(String videoId) => (
  preferred: 'https://i.ytimg.com/vi/$videoId/maxresdefault.jpg',
  fallback: 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
);

/// Its own client: these hosts get no auth headers or API base URL.
final Dio previewDio = Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 6),
    receiveTimeout: const Duration(seconds: 6),
    // Statuses are checked by hand: a 404 here is an answer, not a failure.
    validateStatus: (_) => true,
  ),
);

final _youtubeCache = <String, YouTubePreview>{};
final _youtubeInFlight = <String, Future<YouTubePreview>>{};

/// Synchronous read, so a rebuilt bubble never flashes a placeholder.
YouTubePreview? cachedYouTubePreview(String videoId) => _youtubeCache[videoId];

/// Title and channel from YouTube's oEmbed. Never throws: the card works with
/// just a thumbnail. Permanent answers (private, deleted) are cached; a
/// network blip isn't, so a later build can retry.
Future<YouTubePreview> fetchYouTubePreview(String url, String videoId) {
  final cached = _youtubeCache[videoId];
  if (cached != null) return Future.value(cached);
  return _youtubeInFlight[videoId] ??= () async {
    final untitled = YouTubePreview(videoId: videoId, url: url);
    try {
      // Normalised to a watch URL so youtu.be and /shorts share one cache key.
      final res = await previewDio.get<Map<String, dynamic>>(
        'https://www.youtube.com/oembed',
        queryParameters: {'format': 'json', 'url': 'https://www.youtube.com/watch?v=$videoId'},
      );
      if (res.statusCode != 200 || res.data == null) {
        return _youtubeCache[videoId] = untitled;
      }
      final json = res.data!;
      return _youtubeCache[videoId] = YouTubePreview(
        videoId: videoId,
        url: url,
        title: json['title'] is String ? json['title'] as String : null,
        author: json['author_name'] is String ? json['author_name'] as String : null,
      );
    } catch (_) {
      return untitled;
    } finally {
      _youtubeInFlight.remove(videoId)?.ignore(); // the future being completed here
    }
  }();
}

final _tiktokCache = <String, TikTokPreview>{};
final _tiktokInFlight = <String, Future<TikTokPreview>>{};

TikTokPreview? cachedTikTokPreview(String url) => _tiktokCache[url];

/// Video id, caption, author and thumbnail from TikTok's oEmbed, expanding a
/// share link first. Never throws. Cached only once oEmbed answered with
/// metadata; a rate limit is retried on the next build.
Future<TikTokPreview> fetchTikTokPreview(String url) {
  final cached = _tiktokCache[url];
  if (cached != null) return Future.value(cached);
  return _tiktokInFlight[url] ??= () async {
    final result = TikTokPreview(
      url: url,
      videoId: parseTikTokId(url),
      isPhoto: isTikTokPhoto(url),
    );
    var canonicalUrl = url;
    try {
      if (result.videoId == null && isTikTokShortLink(url)) {
        // HEAD keeps the page body off the wire; the redirect is followed.
        final head = await previewDio.head<void>(url);
        // Share tracking (`_r`, `_t`) stays behind.
        final expanded = head.realUri
            .replace(query: '')
            .toString()
            .replaceFirst(RegExp(r'\?$'), '');
        final id = parseTikTokId(expanded);
        if (id != null) {
          result.videoId = id;
          canonicalUrl = expanded;
        } else if (isTikTokPhoto(expanded)) {
          result.isPhoto = true;
          canonicalUrl = expanded;
        }
      }
      final res = await previewDio.get<Map<String, dynamic>>(
        'https://www.tiktok.com/oembed',
        queryParameters: {'url': canonicalUrl},
      );
      final json = res.statusCode == 200 ? res.data : null;
      if (json != null) {
        final html = json['html'] is String ? json['html'] as String : '';
        // A photo post's id isn't something the video player can play.
        if (!result.isPhoto) {
          result.videoId ??= json['embed_product_id'] is String
              ? json['embed_product_id'] as String
              : RegExp(r'data-video-id="(\d+)"').firstMatch(html)?[1];
        }
        result
          ..title = json['title'] is String && (json['title'] as String).isNotEmpty
              ? json['title'] as String
              : null
          ..author = json['author_name'] is String ? json['author_name'] as String : null
          ..thumbnailUrl = json['thumbnail_url'] is String ? json['thumbnail_url'] as String : null;
      }
    } catch (_) {
      // Offline or timed out: fall through with what we have.
    } finally {
      _tiktokInFlight.remove(url)?.ignore(); // the future being completed here
    }
    if ((result.videoId != null || result.isPhoto) &&
        (result.title != null || result.thumbnailUrl != null)) {
      _tiktokCache[url] = result;
    }
    return result;
  }();
}

/// TikTok's official embed player, chrome trimmed to fit a chat bubble.
String tiktokPlayerUrl(String videoId) => Uri.https('www.tiktok.com', '/player/v1/$videoId', {
  'autoplay': '1',
  'loop': '0',
  'music_info': '0',
  'description': '0',
  'rel': '0',
  'native_context_menu': '0',
  'closed_caption': '0',
}).toString();
