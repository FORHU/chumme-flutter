import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/tokens.dart';
import '../../data/meta_embed.dart';
import '../../providers/inline_video.dart';
import '../../providers/link_previews.dart';
import '../feed_media_size.dart';
import '../inline_autoplay.dart';
import 'embed_web_view.dart';
import 'meta_embed_player.dart';
import 'video_card_frame.dart';

/// Height used until the embed reports its own.
const double _initialEmbedHeight = 420;

/// Facebook's endpoint accepts anything, so a render that never happens is how
/// a bad link fails.
const _renderTimeout = Duration(seconds: 20);

/// Facebook and Instagram videos share the feed's sizing and autoplay rules.
///
/// Instagram / Facebook. Meta's oEmbed has no thumbnail, so the preview is
/// Meta's own live embed, a few at a time (see [maxLiveMetaPreviews]), played
/// in place. Without one (over the cap, failed, or paused under a voice note)
/// the card is a placeholder that opens the post in the app. Port of RN
/// `MetaCard` + `useMetaInlinePreview`.
class MetaPreviewCard extends ConsumerStatefulWidget {
  const MetaPreviewCard({super.key, required this.target, required this.link});

  final PreviewTarget target;
  final MetaLink link;

  @override
  ConsumerState<MetaPreviewCard> createState() => _MetaPreviewCardState();
}

class _MetaPreviewCardState extends ConsumerState<MetaPreviewCard> {
  /// Read in [initState], not on first use: that can be [dispose], where `ref`
  /// throws, and a throw there breaks every other card removed that frame.
  late final MetaInlineSlots _slots;

  bool _failed = false;
  bool _rendered = false;
  double _contentHeight = _initialEmbedHeight;
  Timer? _renderTimer;

  String get _id => widget.target.messageId;

  @override
  void initState() {
    super.initState();
    _slots = ref.read(metaInlineSlotsProvider.notifier);
  }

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
    setState(() => _failed = true);
  }

  /// Takes or gives back a live-embed slot. Runs after the frame: providers
  /// can't change during build.
  void _syncSlot({required bool wantsSlot, required bool hasSlot, required bool slotFree}) {
    if (!mounted) return;
    if (wantsSlot && !hasSlot && slotFree) _slots.acquire(_id);
    if (!wantsSlot && hasSlot) _slots.release(_id);
    if (!wantsSlot) {
      _renderTimer?.cancel();
      _renderTimer = null;
    }
    if (!wantsSlot && _rendered) {
      // A voice note unmounts the embed (its audio can't be paused from
      // outside); it starts unrendered when it comes back.
      setState(() => _rendered = false);
    }
  }

  void _onEmbedReady() {
    if (!mounted || _renderTimer != null || _rendered) return;
    _renderTimer = Timer(_renderTimeout, () {
      if (!_rendered) _fail();
    });
  }

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    final silenced = ref.watch(inlineVideoSilencedProvider);
    final holders = ref.watch(metaInlineSlotsProvider);
    final hasSlot = holders.contains(_id);
    final wantsSlot = !silenced && !_failed;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _syncSlot(
        wantsSlot: wantsSlot,
        hasSlot: hasSlot,
        slotFree: holders.length < maxLiveMetaPreviews,
      ),
    );

    String? html;
    final live = wantsSlot && hasSlot;
    final instagramVideo = link.instagramVideoEmbed != null;
    if (live && !instagramVideo) {
      final embed = ref.watch(metaEmbedProvider(link)).value;
      if (embed?.failure != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fail());
      }
      html = embed?.html;
    }
    final showPlayer = live && (instagramVideo || html != null);
    if (showPlayer) WidgetsBinding.instance.addPostFrameCallback((_) => _onEmbedReady());

    final isInstagram = link.platform == MetaPlatform.instagram;
    final platformName = isInstagram ? 'Instagram' : 'Facebook';
    final logo = isInstagram ? PhosphorIconsFill.instagramLogo : PhosphorIconsFill.facebookLogo;
    final playback = ref.watch(inlineVideoProvider) == _id;
    final inline = ref.read(inlineVideoProvider.notifier);

    Widget card(Size placeholder, {bool autoplaying = false, VoidCallback? hold}) {
      final naturalWidth = !link.isVideo
          ? metaNaturalWidth
          : math.max(placeholder.width, isInstagram ? metaNaturalWidth : facebookMinWidth);
      var scale = math.min(1.0, placeholder.width / naturalWidth);
      if (instagramVideo && _rendered && widget.target.maxMediaHeight != null) {
        // Leave space for comments even with Instagram's own header and footer.
        scale = math.min(scale, widget.target.maxMediaHeight! / _contentHeight);
      }
      return VideoCardFrame(
        target: widget.target,
        size: showPlayer && _rendered
            ? Size(
                instagramVideo ? naturalWidth * scale : placeholder.width,
                (_contentHeight * scale).roundToDouble(),
              )
            : placeholder,
        title: link.label,
        source: PreviewSource(
          icon: logo,
          iconColor: isInstagram ? ChummePalette.instagramPink : ChummePalette.facebookBlue,
          label: isInstagram ? 'instagram.com' : 'facebook.com',
          appName: platformName,
        ),
        playIcon: link.isVideo ? PhosphorIconsFill.play : PhosphorIconsRegular.image,
        playLabel: 'Open ${link.label} in $platformName',
        onPlay: () => openExternally(widget.target.url),
        player: !showPlayer
            ? null
            : _ScaledEmbed(
                scale: scale,
                naturalWidth: naturalWidth,
                contentHeight: _contentHeight,
                rendered: _rendered,
                logo: logo,
                child: MetaEmbedView(
                  link: link,
                  html: html,
                  onRendered: () {
                    _renderTimer?.cancel();
                    setState(() => _rendered = true);
                  },
                  onHeight: (h) => setState(() => _contentHeight = h),
                  onFailed: _fail,
                  active: playback || autoplaying,
                  onPlaying: () => inline.play(_id),
                  onEnded: () {
                    hold?.call();
                    inline.stop(_id);
                  },
                ),
              ),
      );
    }

    if (!link.isVideo) return card(previewMediaSize(context));
    return InlineAutoplay(
      messageId: _id,
      enabled: showPlayer,
      builder: (context, {required autoplaying, required hold}) => LayoutBuilder(
        builder: (context, constraints) => card(
          feedMediaSize(
            context,
            maxWidth: constraints.maxWidth,
            aspectRatio: link.isReel ? 9 / 16 : 16 / 9,
            maxHeight: widget.target.maxMediaHeight,
          ),
          autoplaying: autoplaying,
          hold: hold,
        ),
      ),
    );
  }
}

/// Meta's embed laid out at its natural width and scaled down to the card,
/// with a cover until it has rendered.
class _ScaledEmbed extends StatelessWidget {
  const _ScaledEmbed({
    required this.scale,
    required this.naturalWidth,
    required this.contentHeight,
    required this.rendered,
    required this.logo,
    required this.child,
  });

  final double scale;
  final double naturalWidth;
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
            child: SizedBox(width: naturalWidth, height: contentHeight, child: child),
          ),
        ),
        if (!rendered)
          IgnorePointer(
            child: ColoredBox(
              color: ChummePalette.black,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 12,
                children: [
                  PreviewPlaceholderIcon(logo),
                  const SizedBox.square(dimension: 18, child: PreviewSpinner()),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
