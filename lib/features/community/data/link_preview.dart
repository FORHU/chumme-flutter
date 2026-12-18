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

/// Title and channel from YouTube's oEmbed. Both null for a private, deleted
/// or non-embeddable video, which oEmbed answers with a 401/404.
class YouTubePreview {
  const YouTubePreview({this.title, this.author});

  final String? title;
  final String? author;
}

class TikTokPreview {
  const TikTokPreview({
    this.videoId,
    this.isPhoto = false,
    this.title,
    this.author,
    this.thumbnailUrl,
  });

  /// Null when a short link couldn't be expanded, or for a photo post; the
  /// card can't play then.
  final String? videoId;

  /// A photo post: shown, but opened in TikTok rather than played.
  final bool isPhoto;
  final String? title;
  final String? author;
  final String? thumbnailUrl;

  /// Worth keeping for the session: we know what it is and oEmbed answered.
  /// A rate-limited lookup isn't, so the next build retries.
  bool get resolved => (videoId != null || isPhoto) && (title != null || thumbnailUrl != null);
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

/// TikTok's official embed player, chrome trimmed to fit a chat bubble.
///
/// Without [autoplay] it sits on the video's first frame with its own play
/// button, which is the bubble's thumbnail: TikTok's oEmbed stopped returning
/// `thumbnail_url` (checked 2026-11-18), so there is no image to show instead.
String tiktokPlayerUrl(String videoId, {bool autoplay = true}) =>
    Uri.https('www.tiktok.com', '/player/v1/$videoId', {
      'autoplay': autoplay ? '1' : '0',
      'loop': '0',
      'music_info': '0',
      'description': '0',
      'rel': '0',
      'native_context_menu': '0',
      'closed_caption': '0',
    }).toString();
