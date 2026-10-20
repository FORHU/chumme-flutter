import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../data/link_preview.dart';
import '../../data/meta_embed.dart';
import '../../providers/inline_video.dart';
import 'embed_web_view.dart';
import 'meta_embed_player.dart';
import 'tiktok_player.dart';

/// Inline video preview inside a chat bubble. Port of RN `LinkPreviewCard.tsx`.
///
/// YouTube (incl. Shorts) and TikTok show thumbnail and title, and the
/// platform's real player on tap. Instagram and Facebook show Meta's own live
/// embed (their oEmbed has no thumbnail or title to show instead).
///
/// Renders nothing for a URL it can't preview.
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({
    super.key,
    required this.url,
    required this.messageId,
    required this.isOwn,
    this.hasTextBelow = true,
    this.onLongPress,
  });

  final String url;

  /// Identifies this bubble to the one-player-at-a-time rule.
  final String messageId;
  final bool isOwn;

  /// False when the card is the bubble's only content, so it drops its gap.
  final bool hasTextBelow;

  /// The bubble's long press, so holding the card still opens message options.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => switch (videoPlatformOf(url)) {
    VideoPlatform.youtube => _YouTubeCard(this),
    VideoPlatform.tiktok => _TikTokCard(this),
    VideoPlatform.instagram || VideoPlatform.facebook => _MetaCard(this),
    null => const SizedBox.shrink(),
  };
}

/// Portrait frames are capped narrower so a 9:16 video doesn't fill the screen.
const double _portraitMaxWidth = 230;

/// Players need concrete sizes, so this mirrors the bubble's geometry: row
/// padding 12×2, content max 75%, bubble padding 14×2. Keep in sync with
/// `ChatMessageBubble`.
Size _mediaSize(BuildContext context, {required bool portrait}) {
  final windowWidth = MediaQuery.sizeOf(context).width;
  final bubbleWidth = math.max(180.0, ((windowWidth - 24) * 0.75).floorToDouble() - 28);
  if (portrait) {
    final width = math.min(bubbleWidth, _portraitMaxWidth);
    return Size(width, (width * 16 / 9).roundToDouble());
  }
  return Size(bubbleWidth, (bubbleWidth * 9 / 16).roundToDouble());
}

// ── YouTube ─────────────────────────────────────────────────────────────────

class _YouTubeCard extends ConsumerStatefulWidget {
  const _YouTubeCard(this.card);

  final LinkPreviewCard card;

  @override
  ConsumerState<_YouTubeCard> createState() => _YouTubeCardState();
}

class _YouTubeCardState extends ConsumerState<_YouTubeCard> {
  late final YouTubeLink? _link = parseYouTubeLink(widget.card.url);
  YouTubePreview? _preview;
  bool _thumbnailFailed = false;

  @override
  void initState() {
    super.initState();
    final link = _link;
    if (link == null) return;
    _preview = cachedYouTubePreview(link.videoId);
    if (_preview == null) {
      fetchYouTubePreview(widget.card.url, link.videoId).then((p) {
        if (mounted) setState(() => _preview = p);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = _link;
    if (link == null) return const SizedBox.shrink();
    final card = widget.card;
    final active = ref.watch(inlineVideoProvider) == card.messageId;
    final silenced = ref.watch(inlineVideoSilencedProvider);
    final size = _mediaSize(context, portrait: link.isShort);
    final thumbs = youtubeThumbnailUrls(link.videoId);
    final title = _preview?.title ?? (link.isShort ? 'YouTube Short' : 'YouTube video');

    return _VideoCardFrame(
      size: size,
      card: card,
      isActive: active,
      thumbnailUrl: _thumbnailFailed ? thumbs.fallback : thumbs.preferred,
      onThumbnailError: () {
        if (!_thumbnailFailed) setState(() => _thumbnailFailed = true);
      },
      placeholderIcon: PhosphorIconsFill.youtubeLogo,
      playLabel: _preview?.title != null ? 'Play ${_preview!.title}' : 'Play YouTube video',
      onPlay: () => ref.read(inlineVideoProvider.notifier).play(card.messageId),
      onClose: () => ref.read(inlineVideoProvider.notifier).stop(card.messageId),
      player: active
          ? _YouTubePlayer(
              videoId: link.videoId,
              size: size,
              silenced: silenced,
              onEnded: () => ref.read(inlineVideoProvider.notifier).stop(card.messageId),
            )
          : null,
      title: title,
      sourceIcon: PhosphorIconsFill.youtubeLogo,
      sourceIconColor: const Color(0xFFFF0000),
      sourceLabel: _preview?.author ?? 'youtube.com',
      openLabel: 'Open in YouTube',
    );
  }
}

class _YouTubePlayer extends StatefulWidget {
  const _YouTubePlayer({
    required this.videoId,
    required this.size,
    required this.silenced,
    required this.onEnded,
  });

  final String videoId;
  final Size size;
  final bool silenced;
  final VoidCallback onEnded;

  @override
  State<_YouTubePlayer> createState() => _YouTubePlayerState();
}

class _YouTubePlayerState extends State<_YouTubePlayer> {
  late final _controller = YoutubePlayerController.fromVideoId(
    videoId: widget.videoId,
    autoPlay: !widget.silenced,
    params: YoutubePlayerParams(
      mute: widget.silenced,
      showFullscreenButton: true,
      strictRelatedVideos: true,
      showVideoAnnotations: false,
    ),
  );
  StreamSubscription<YoutubePlayerValue>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = _controller.listen((value) {
      if (value.playerState == PlayerState.ended) widget.onEnded();
    });
  }

  @override
  void didUpdateWidget(_YouTubePlayer old) {
    super.didUpdateWidget(old);
    if (old.silenced == widget.silenced) return;
    if (widget.silenced) {
      _controller
        ..pauseVideo()
        ..mute();
    } else {
      _controller
        ..unMute()
        ..playVideo();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => YoutubePlayer(
    controller: _controller,
    aspectRatio: widget.size.width / widget.size.height,
    backgroundColor: Colors.black,
    // A vertical drag on the player must scroll the chat, not go fullscreen.
    enableFullScreenOnVerticalDrag: false,
    autoFullScreen: false,
  );
}

// ── TikTok ──────────────────────────────────────────────────────────────────

class _TikTokCard extends ConsumerStatefulWidget {
  const _TikTokCard(this.card);

  final LinkPreviewCard card;

  @override
  ConsumerState<_TikTokCard> createState() => _TikTokCardState();
}

class _TikTokCardState extends ConsumerState<_TikTokCard> {
  late TikTokPreview? _preview = cachedTikTokPreview(widget.card.url);
  late bool _loading = _preview == null;
  bool _thumbnailFailed = false;

  @override
  void initState() {
    super.initState();
    if (_preview != null) return;
    fetchTikTokPreview(widget.card.url).then((p) {
      if (mounted) {
        setState(() {
          _preview = p;
          _loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final isPhoto = _preview?.isPhoto ?? isTikTokPhoto(card.url);
    final videoId = isPhoto ? null : (_preview?.videoId ?? parseTikTokId(card.url));
    final active = ref.watch(inlineVideoProvider) == card.messageId && videoId != null;
    final silenced = ref.watch(inlineVideoSilencedProvider);
    final thumbnail = _thumbnailFailed ? null : _preview?.thumbnailUrl;
    final title = _preview?.title;

    return _VideoCardFrame(
      size: _mediaSize(context, portrait: true),
      card: card,
      isActive: active,
      thumbnailUrl: thumbnail,
      onThumbnailError: () {
        if (!_thumbnailFailed) setState(() => _thumbnailFailed = true);
      },
      placeholderIcon: PhosphorIconsFill.tiktokLogo,
      // A photo post isn't a video: no play promise, and it opens in TikTok.
      playIcon: isPhoto ? PhosphorIconsRegular.image : PhosphorIconsFill.play,
      // Still expanding a share link: nothing to play yet.
      loading: _loading && videoId == null && !isPhoto,
      playLabel: isPhoto
          ? 'Open TikTok photo post in TikTok'
          : (title != null ? 'Play $title' : 'Play TikTok video'),
      // A photo post, or a share link that never expanded, can't be embedded;
      // hand it to TikTok.
      onPlay: videoId != null
          ? () => ref.read(inlineVideoProvider.notifier).play(card.messageId)
          : () => openExternally(card.url),
      onClose: () => ref.read(inlineVideoProvider.notifier).stop(card.messageId),
      player: active
          ? TikTokPlayer(
              videoId: videoId,
              silenced: silenced,
              onEnded: () => ref.read(inlineVideoProvider.notifier).stop(card.messageId),
            )
          : null,
      title: title ?? (isPhoto ? 'TikTok photo' : 'TikTok video'),
      sourceIcon: PhosphorIconsFill.tiktokLogo,
      sourceIconColor: Colors.white,
      sourceLabel: _preview?.author ?? 'tiktok.com',
      openLabel: 'Open in TikTok',
    );
  }
}

// ── Instagram / Facebook ────────────────────────────────────────────────────

/// Height used until the embed reports its own.
const double _initialEmbedHeight = 420;

/// Facebook's endpoint accepts anything, so a render that never happens is how
/// a bad link fails.
const _renderTimeout = Duration(seconds: 10);

/// Meta's oEmbed has no thumbnail, so the preview is Meta's own live embed,
/// a few at a time (see [maxLiveMetaPreviews]); the reader plays it in place.
/// Without a live embed (over the cap, failed, or paused under a voice note)
/// the card is a placeholder that opens the post in Instagram / Facebook.
/// Port of RN `MetaCard` + `useMetaInlinePreview`.
class _MetaCard extends ConsumerStatefulWidget {
  const _MetaCard(this.card);

  final LinkPreviewCard card;

  @override
  ConsumerState<_MetaCard> createState() => _MetaCardState();
}

class _MetaCardState extends ConsumerState<_MetaCard> {
  late final MetaLink? _link = parseMetaLink(widget.card.url);
  late final MetaInlineSlots _slots = ref.read(metaInlineSlotsProvider.notifier);

  String? _html;
  bool _fetching = false;
  bool _failed = false;
  bool _rendered = false;
  double _contentHeight = _initialEmbedHeight;
  Timer? _renderTimer;

  String get _id => widget.card.messageId;

  @override
  void dispose() {
    _renderTimer?.cancel();
    // Not during the tree's teardown: providers can't change mid-build.
    final slots = _slots;
    final id = _id;
    Future.microtask(() {
      try {
        slots.release(id);
      } catch (_) {
        // The room (and its slots) went away with this card.
      }
    });
    super.dispose();
  }

  void _fail() {
    if (!mounted || _failed) return;
    _renderTimer?.cancel();
    setState(() {
      _failed = true;
      _html = null;
    });
  }

  /// Takes or gives back a live-embed slot, and loads the embed once it has one.
  void _sync({required bool wantsSlot, required bool hasSlot, required bool slotFree}) {
    if (!wantsSlot) {
      if (hasSlot) _slots.release(_id);
      if (_html != null || _rendered) {
        // A voice note unmounts the embed (its audio can't be paused from
        // outside); it starts unrendered when it comes back.
        setState(() {
          _html = null;
          _rendered = false;
        });
      }
      _renderTimer?.cancel();
      return;
    }
    if (!hasSlot) {
      if (slotFree) _slots.acquire(_id);
      return;
    }
    if (_html != null || _fetching) return;
    _fetching = true;
    fetchMetaEmbed(_link!, metaNaturalWidth).then((result) {
      _fetching = false;
      if (!mounted) return;
      if (result.html == null) return _fail();
      setState(() => _html = result.html);
      _renderTimer?.cancel();
      _renderTimer = Timer(_renderTimeout, () {
        if (!_rendered) _fail();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final link = _link;
    if (link == null) return const SizedBox.shrink();
    final card = widget.card;
    final silenced = ref.watch(inlineVideoSilencedProvider);
    final holders = ref.watch(metaInlineSlotsProvider);
    final hasSlot = holders.contains(_id);
    final wantsSlot = !silenced && !_failed;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _sync(
          wantsSlot: wantsSlot,
          hasSlot: hasSlot,
          slotFree: holders.length < maxLiveMetaPreviews,
        );
      }
    });

    final isInstagram = link.platform == MetaPlatform.instagram;
    final platformName = isInstagram ? 'Instagram' : 'Facebook';
    final placeholder = _mediaSize(context, portrait: false);
    final html = wantsSlot && hasSlot ? _html : null;
    final scale = metaScale(placeholder.width);
    final mediaSize = html != null && _rendered
        ? Size(placeholder.width, (_contentHeight * scale).roundToDouble())
        : placeholder;
    final logo = isInstagram ? PhosphorIconsFill.instagramLogo : PhosphorIconsFill.facebookLogo;

    return _VideoCardFrame(
      size: mediaSize,
      card: card,
      isActive: html != null,
      closable: false,
      thumbnailUrl: null,
      onThumbnailError: () {},
      placeholderIcon: logo,
      playIcon: link.isVideo ? PhosphorIconsFill.play : PhosphorIconsRegular.image,
      playLabel: 'Open ${link.label} in $platformName',
      onPlay: () => openExternally(card.url),
      onClose: () {},
      player: html == null
          ? null
          : _ScaledEmbed(
              scale: scale,
              contentHeight: _contentHeight,
              rendered: _rendered,
              logo: logo,
              child: MetaEmbedView(
                platform: link.platform,
                html: html,
                onRendered: () {
                  _renderTimer?.cancel();
                  setState(() => _rendered = true);
                },
                onHeight: (h) => setState(() => _contentHeight = h),
                onFailed: _fail,
              ),
            ),
      title: link.label,
      sourceIcon: logo,
      sourceIconColor: isInstagram ? const Color(0xFFE1306C) : const Color(0xFF1877F2),
      sourceLabel: isInstagram ? 'instagram.com' : 'facebook.com',
      openLabel: 'Open in $platformName',
    );
  }
}

/// Meta's embed laid out at its natural width and scaled down to the card,
/// with a cover until it has rendered.
class _ScaledEmbed extends StatelessWidget {
  const _ScaledEmbed({
    required this.scale,
    required this.contentHeight,
    required this.rendered,
    required this.logo,
    required this.child,
  });

  final double scale;
  final double contentHeight;
  final bool rendered;
  final IconData logo;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: 0,
          minHeight: 0,
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.topLeft,
            child: SizedBox(width: metaNaturalWidth, height: contentHeight, child: child),
          ),
        ),
        if (!rendered)
          IgnorePointer(
            child: ColoredBox(
              color: Colors.black,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 12,
                children: [
                  Icon(logo, size: 36, color: Colors.white.withValues(alpha: 0.35)),
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

// ── Shared chrome ───────────────────────────────────────────────────────────

/// What every platform's card shares: the media area, a close button, and the
/// title/source row that opens the post in its app.
class _VideoCardFrame extends StatelessWidget {
  const _VideoCardFrame({
    required this.size,
    required this.card,
    required this.isActive,
    required this.thumbnailUrl,
    required this.onThumbnailError,
    required this.placeholderIcon,
    required this.playLabel,
    required this.onPlay,
    required this.onClose,
    required this.player,
    required this.title,
    required this.sourceIcon,
    required this.sourceIconColor,
    required this.sourceLabel,
    required this.openLabel,
    this.playIcon = PhosphorIconsFill.play,
    this.closable = true,
    this.loading = false,
  });

  final Size size;
  final LinkPreviewCard card;
  final bool isActive;
  final String? thumbnailUrl;
  final VoidCallback onThumbnailError;

  /// On the dark ground when there's no thumbnail (yet).
  final IconData placeholderIcon;

  /// A post that may be a photo shouldn't promise a video.
  final IconData playIcon;

  /// False when the player has its own controls a close button would cover.
  final bool closable;
  final bool loading;
  final String playLabel;
  final VoidCallback onPlay;
  final VoidCallback onClose;
  final Widget? player;
  final String title;
  final IconData sourceIcon;
  final Color sourceIconColor;
  final String sourceLabel;
  final String openLabel;

  @override
  Widget build(BuildContext context) {
    final white55 = Colors.white.withValues(alpha: 0.55);
    return Container(
      width: size.width,
      margin: EdgeInsets.only(bottom: card.hasTextBelow ? 6 : 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        // The own bubble is brand pink, so the card needs its own darker ground.
        color: card.isOwn
            ? Colors.black.withValues(alpha: 0.3)
            : Colors.white.withValues(alpha: 0.06),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: size.width,
            height: size.height,
            color: Colors.black,
            child: isActive && player != null
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      player!,
                      if (closable)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Semantics(
                            button: true,
                            label: 'Close video',
                            child: GestureDetector(
                              onTap: onClose,
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  PhosphorIconsBold.x,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  )
                : Semantics(
                    button: true,
                    label: playLabel,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: loading ? null : onPlay,
                      onLongPress: card.onLongPress,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (thumbnailUrl != null)
                            Image.network(
                              thumbnailUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) {
                                WidgetsBinding.instance.addPostFrameCallback(
                                  (_) => onThumbnailError(),
                                );
                                return const SizedBox.shrink();
                              },
                            )
                          else
                            Center(
                              child: Icon(
                                placeholderIcon,
                                size: 36,
                                color: Colors.white.withValues(alpha: 0.35),
                              ),
                            ),
                          Center(
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                              ),
                              child: loading
                                  ? const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(playIcon, size: 20, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          // The whole title/source block opens the post in its app.
          Semantics(
            link: true,
            label: '$title, $sourceLabel. $openLabel',
            excludeSemantics: true,
            child: InkWell(
              onTap: () => openExternally(card.url),
              onLongPress: card.onLongPress,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 17 / 13,
                      ),
                    ),
                    Row(
                      spacing: 5,
                      children: [
                        Icon(sourceIcon, size: 12, color: sourceIconColor),
                        Expanded(
                          child: Text(
                            sourceLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: white55),
                          ),
                        ),
                        Icon(PhosphorIconsRegular.arrowSquareOut, size: 14, color: white55),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
