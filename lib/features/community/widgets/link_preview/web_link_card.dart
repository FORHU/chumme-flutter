import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/web_preview.dart';
import '../../providers/link_previews.dart';
import 'embed_web_view.dart';

/// A shared article or page, the way a feed shows one: its picture, the site,
/// the headline and a line of summary. Tapping opens it in the browser.
///
/// While the page is read it shows the site's name; a page that says nothing
/// about itself, or can't be reached, gets a slim card with the site and link.
class WebLinkCard extends ConsumerWidget {
  const WebLinkCard({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lookup = ref.watch(webPreviewProvider(url));
    final preview = lookup.value;
    final host = preview?.host ?? hostOf(url);

    final Widget body;
    if (lookup.isLoading && preview == null) {
      body = ChummeSkeleton(
        label: 'Loading link preview',
        child: _Slim(host: host, url: url, loading: true),
      );
    } else if (preview == null || preview.isBare) {
      body = _Slim(host: host, url: url);
    } else {
      body = _Full(preview: preview);
    }

    final title = preview?.title;
    return Semantics(
      button: true,
      link: true,
      label: title == null ? 'Open link, $host' : 'Open link: $title, $host',
      excludeSemantics: true,
      child: _Frame(onTap: () => openExternally(url), child: body),
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final radius = BorderRadius.circular(ChummeRadius.md);
    return Material(
      color: c.bgCanvas,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: c.hairlineLight),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: child),
    );
  }
}

/// Picture on top, then site, headline and summary.
class _Full extends StatelessWidget {
  const _Full({required this.preview});

  final WebPreview preview;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final image = preview.imageUrl;
    final site = preview.siteName ?? preview.host;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (image != null)
          AspectRatio(
            aspectRatio: 1.91,
            child: CachedNetworkImage(
              imageUrl: image,
              fit: BoxFit.cover,
              fadeInDuration: const Duration(milliseconds: 150),
              placeholder: (_, _) => ColoredBox(color: c.surfaceCard),
              // No picture after all: the words still make the card.
              errorWidget: (_, _, _) => ColoredBox(
                color: c.surfaceCard,
                child: Icon(PhosphorIconsRegular.globe, color: c.textMuted, size: 32),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            ChummeSpace.s3,
            ChummeSpace.s2,
            ChummeSpace.s3,
            ChummeSpace.s3,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                site.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.labelSmall?.copyWith(
                  fontSize: ChummeType.caption,
                  letterSpacing: 0.4,
                  color: c.textMuted,
                ),
              ),
              if (preview.title case final title?)
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall?.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
              if (preview.description case final description?)
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: c.textSecondary, height: 1.35),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A globe (or Facebook's logo), the site, and the link.
class _Slim extends StatelessWidget {
  const _Slim({required this.host, required this.url, this.loading = false});

  final String host;
  final String url;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final isFacebook = isFacebookUrl(url);
    return Padding(
      padding: const EdgeInsets.all(ChummeSpace.s3),
      child: Row(
        spacing: ChummeSpace.s3,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: c.surfaceCard,
              borderRadius: BorderRadius.circular(ChummeRadius.sm),
            ),
            child: Icon(
              isFacebook ? PhosphorIconsFill.facebookLogo : PhosphorIconsRegular.globe,
              color: isFacebook ? ChummePalette.facebookBlue : c.textMuted,
              size: 22,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  host,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall?.copyWith(color: c.textPrimary, fontWeight: FontWeight.w600),
                ),
                if (loading)
                  const ChummeSkeletonBar(width: 160, height: 11)
                else
                  Text(
                    url,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall?.copyWith(color: c.textMuted),
                  ),
              ],
            ),
          ),
          Icon(PhosphorIconsRegular.arrowSquareOut, color: c.textMuted, size: 18),
        ],
      ),
    );
  }
}
