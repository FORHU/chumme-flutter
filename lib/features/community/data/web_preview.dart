import 'link_preview.dart';

/// What a web page says about itself for a share card: its Open Graph (or
/// Twitter card, or plain `<title>`) tags. Any field can be missing; [host]
/// never is, so a card always has something to show.
class WebPreview {
  const WebPreview({
    required this.url,
    required this.host,
    this.title,
    this.description,
    this.imageUrl,
    this.siteName,
  });

  /// The link as posted, which the card opens.
  final String url;

  /// Where the link ended up, without `www.`: "abs-cbn.com".
  final String host;
  final String? title;
  final String? description;
  final String? imageUrl;
  final String? siteName;

  /// Nothing worth a big card: just the host and the link.
  bool get isBare => title == null && imageUrl == null;
}

/// The first link in [text] that isn't a video the app plays itself
/// (YouTube, TikTok, Facebook, Instagram get their own player cards).
String? findWebLink(String text) {
  for (final segment in splitMessageByLinks(text)) {
    if (segment is LinkSegment && videoPlatformOf(segment.value) == null) return segment.value;
  }
  return null;
}

/// "abs-cbn.com" from a URL, or the URL itself if it won't parse.
String hostOf(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  if (host.isEmpty) return url;
  return host.startsWith('www.') ? host.substring(4) : host;
}

/// Whether [url] is on Facebook itself, not a lookalike host.
bool isFacebookUrl(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return const [
    'facebook.com',
    'fb.com',
    'fb.me',
    'fb.watch',
  ].any((h) => host == h || host.endsWith('.$h'));
}

/// Facebook's login page, served in place of a post it won't show. A share
/// link that stayed put is the same page under the link's own address, with
/// "Log in or sign up to view" (localised) as its og:title.
bool _isFacebookLoginWall(Uri pageUrl) =>
    pageUrl.path.startsWith('/login') || pageUrl.path.startsWith('/share/');

/// A card for [url] from [html], the page it led to at [pageUrl] (after
/// redirects, so a share.google link reads as the article it opens).
///
/// Reads only the `<head>`. A relative image is resolved against [pageUrl],
/// and an `http:` one is asked for over https, which Android requires.
WebPreview parseWebPreview({required String url, required Uri pageUrl, required String html}) {
  final onFacebook = isFacebookUrl(pageUrl.toString());
  if (onFacebook && _isFacebookLoginWall(pageUrl)) {
    return WebPreview(url: url, host: hostOf(pageUrl.toString()));
  }
  final headEnd = html.toLowerCase().indexOf('</head>');
  final head = headEnd < 0 ? html : html.substring(0, headEnd);

  final meta = <String, String>{};
  for (final tag in _metaTag.allMatches(head)) {
    String? key;
    String? content;
    for (final attr in _attribute.allMatches(tag[0]!)) {
      final name = attr[1]!.toLowerCase();
      final value = attr[3] ?? attr[4] ?? attr[5] ?? '';
      if (name == 'property' || name == 'name') key ??= value.toLowerCase();
      if (name == 'content') content = value;
    }
    if (key != null && content != null) meta.putIfAbsent(key, () => _clean(content!));
  }

  String? first(List<String> keys) {
    for (final k in keys) {
      final v = meta[k];
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  // A private or deleted Facebook post has no tags, only <title>Facebook</title>.
  final titleTag = onFacebook ? null : _titleTag.firstMatch(head)?[1];
  final title =
      first(const ['og:title', 'twitter:title']) ??
      (titleTag == null || _clean(titleTag).isEmpty ? null : _clean(titleTag));

  return WebPreview(
    url: url,
    host: hostOf(pageUrl.toString()),
    title: title,
    description: first(const ['og:description', 'twitter:description', 'description']),
    siteName: first(const ['og:site_name', 'application-name']),
    imageUrl: _absoluteImage(
      first(const ['og:image:secure_url', 'og:image', 'twitter:image', 'twitter:image:src']),
      pageUrl,
    ),
  );
}

final _metaTag = RegExp(r'<meta\b[^>]*>', caseSensitive: false);
final _attribute = RegExp(r'''([a-zA-Z_:-]+)\s*=\s*("([^"]*)"|'([^']*)'|([^\s"'>]+))''');
final _titleTag = RegExp(r'<title[^>]*>([^<]*)</title>', caseSensitive: false);

String? _absoluteImage(String? raw, Uri pageUrl) {
  if (raw == null) return null;
  final resolved = Uri.tryParse(raw);
  if (resolved == null) return null;
  var uri = pageUrl.resolveUri(resolved);
  if (uri.scheme == 'http') uri = uri.replace(scheme: 'https');
  return uri.scheme == 'https' ? uri.toString() : null;
}

/// Entities decoded, whitespace collapsed.
String _clean(String raw) => raw
    .replaceAllMapped(_entity, (m) {
      final e = m[1]!;
      if (e.startsWith('#x') || e.startsWith('#X')) {
        return _char(int.tryParse(e.substring(2), radix: 16)) ?? m[0]!;
      }
      if (e.startsWith('#')) return _char(int.tryParse(e.substring(1))) ?? m[0]!;
      return _named[e.toLowerCase()] ?? m[0]!;
    })
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

final _entity = RegExp(r'&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z]+);');
const _named = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': ' ',
  'ndash': '–',
  'mdash': '—',
  'hellip': '…',
  'rsquo': '’',
  'lsquo': '‘',
  'rdquo': '”',
  'ldquo': '“',
};

String? _char(int? code) =>
    code == null || code <= 0 || code > 0x10FFFF ? null : String.fromCharCode(code);
