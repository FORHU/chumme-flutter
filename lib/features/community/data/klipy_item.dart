import '../../../core/api/json.dart';

/// What the picker offers: KLIPY's GIF or sticker library.
enum KlipyKind {
  gif('gifs', 'GIF'),
  sticker('stickers', 'Sticker');

  const KlipyKind(this.path, this.label);

  /// The URL segment, `api/v1/{key}/{path}/search`.
  final String path;

  /// Also the message text, which older app builds show instead.
  final String label;

  static KlipyKind? fromName(Object? name) =>
      KlipyKind.values.where((k) => k.name == name).firstOrNull;
}

/// One GIF or sticker from KLIPY: the grid shows [previewUrl], a sent message
/// shows [url]. URLs are KLIPY's own and must be used as given (their
/// integration rules), so nothing here rewrites them.
class KlipyItem {
  const KlipyItem({
    required this.kind,
    required this.slug,
    required this.url,
    required this.previewUrl,
    required this.width,
    required this.height,
    this.title = '',
  });

  final KlipyKind kind;
  final String slug;
  final String url;
  final String previewUrl;
  final int width;
  final int height;
  final String title;

  double get aspectRatio => height <= 0 ? 1 : width / height;

  /// What's stored on the message (`RoomMessage.attachment` on the server,
  /// checked by `parseMessageAttachment`).
  Json toAttachment() => {
    'provider': 'klipy',
    'kind': kind.name,
    'slug': slug,
    'url': url,
    'previewUrl': previewUrl,
    'width': width,
    'height': height,
    if (title.isNotEmpty) 'title': title,
  };

  /// The other way: a message's `attachment`, or null if it has none we can
  /// show.
  static KlipyItem? fromAttachment(Object? json) {
    if (json is! Map || json['provider'] != 'klipy') return null;
    final kind = KlipyKind.fromName(json['kind']);
    final slug = json['slug'];
    final url = json['url'];
    final w = json['width'];
    final h = json['height'];
    if (kind == null || slug is! String || url is! String || w is! num || h is! num) return null;
    final preview = json['previewUrl'];
    return KlipyItem(
      kind: kind,
      slug: slug,
      url: url,
      previewUrl: preview is String ? preview : url,
      width: w.round(),
      height: h.round(),
      title: json['title'] as String? ?? '',
    );
  }

  /// One result from a search or trending response, or null for anything that
  /// isn't a usable item (an ad, or one with no media we can show).
  ///
  /// Sizes come as `file.{hd,md,sm,xs}.{gif,webp,...}`. Messages use `md`
  /// (sharp enough for a 220px bubble), the grid `sm`. WebP before GIF: it's
  /// smaller, and Flutter plays both.
  static KlipyItem? fromJson(Json json, KlipyKind kind) {
    final slug = json['slug'];
    final file = json['file'];
    if (slug is! String || slug.isEmpty || file is! Map) return null;
    final full = _pick(file, const ['md', 'hd', 'sm']);
    if (full == null) return null;
    final preview = _pick(file, const ['sm', 'xs', 'md']) ?? full;
    return KlipyItem(
      kind: kind,
      slug: slug,
      url: full.url,
      previewUrl: preview.url,
      width: full.width,
      height: full.height,
      title: json['title'] as String? ?? '',
    );
  }

  static ({String url, int width, int height})? _pick(
    Map<Object?, Object?> file,
    List<String> sizes,
  ) {
    for (final size in sizes) {
      final formats = file[size];
      if (formats is! Map) continue;
      for (final format in const ['webp', 'gif']) {
        final f = formats[format];
        if (f is! Map) continue;
        final url = f['url'];
        final w = f['width'];
        final h = f['height'];
        if (url is String && url.startsWith('https://') && w is num && h is num && w > 0 && h > 0) {
          return (url: url, width: w.round(), height: h.round());
        }
      }
    }
    return null;
  }
}
