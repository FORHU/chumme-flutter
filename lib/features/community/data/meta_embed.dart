/// Instagram and Facebook links in chat bubbles. Port of RN
/// `modules/community/utils/metaEmbed.ts`.
///
/// Instagram videos use the embed page directly so the WebView can control its
/// video element. Other Instagram posts use oEmbed, which returns only embed
/// markup: no title, thumbnail or author (removed 2025-11-03). Facebook skips
/// oEmbed, whose answer is only the markup Meta's JS SDK reads
/// ([facebookVideoHtml]). The SDK rather than its bare plugin iframe
/// (facebook.com/plugins/video.php), because only the SDK can start and pause
/// the video: the iframe's `autoplay` is ignored on phones (checked 2026-12-21).
///
/// Facebook posts, photos and pages aren't videos, so they aren't handled here:
/// they get the web card, which reads the page's og tags (`web_preview.dart`).
///
/// Nothing here fetches og tags, video files or thumbnails, and nothing is
/// kept beyond a per-session in-memory map: Instagram's oEmbed terms allow the
/// response only for showing the embed. Tokenless since Meta's 2026-06-15
/// change (1,000 requests per endpoint per hour); the Graph host is fixed.
library;

import 'dart:convert' show HtmlEscape, HtmlEscapeMode;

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

  /// Reels play portrait; everything else is taken for a wide video until its
  /// player says otherwise.
  final bool isReel;

  /// An Instagram /p/ post may be a photo, so it gets no "play" affordance.
  final bool isVideo;

  /// Tracking-free URL handed to oEmbed and to "open in app".
  final String canonicalUrl;

  /// Only known videos get playback controls. A /p/ link may be a photo.
  Uri? get instagramVideoEmbed => platform == MetaPlatform.instagram && isVideo
      ? Uri.parse(canonicalUrl).resolve('embed/')
      : null;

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

/// Instagram accepts 320-658 for maxwidth.
int clampEmbedWidth(double maxWidth) => maxWidth.clamp(320, 658).round();

/// The markup Meta's JavaScript SDK turns into its video player, which fills
/// the page's width at the video's own shape.
String facebookVideoHtml(MetaLink link) =>
    '<div id="fb-root"></div>'
    '<div class="fb-video" data-href="${const HtmlEscape(HtmlEscapeMode.attribute).convert(link.canonicalUrl)}" '
    'data-width="auto" data-show-text="false" data-allowfullscreen="true"></div>';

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

/// Width Instagram's embed is asked for and laid out at. Instagram's embed won't go
/// below 326px, wider than a chat bubble, so the card scales it down.
const double metaNaturalWidth = 326;

/// The narrowest Facebook's video player goes.
const double facebookMinWidth = 220;
