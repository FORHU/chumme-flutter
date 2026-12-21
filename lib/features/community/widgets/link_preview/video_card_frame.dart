import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'embed_web_view.dart';

import '../../../../ds/tokens.dart';

/// What every preview card knows about the bubble it sits in.
class PreviewTarget {
  const PreviewTarget({
    required this.url,
    required this.messageId,
    required this.isOwn,
    required this.hasTextBelow,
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
}

/// Portrait frames are capped narrower so a 9:16 video doesn't fill the screen.
/// TikTok goes past this: see [tikTokMediaSize].
const double _portraitMaxWidth = 230;

/// How much of the screen's height a TikTok may take.
const double _tikTokMaxHeightFactor = 0.85;

/// Players need concrete sizes, so this mirrors the message card's geometry:
/// card margin 12×2, card border 1×2, content inset 12×2. A landscape video
/// fills the card's whole content width. Keep in sync with `ChatMessageBubble`.
Size previewMediaSize(BuildContext context, {required bool portrait}) {
  final windowWidth = MediaQuery.sizeOf(context).width;
  final bubbleWidth = math.max(180.0, (windowWidth - 50).floorToDouble());
  if (portrait) {
    final width = math.min(bubbleWidth, _portraitMaxWidth);
    return Size(width, (width * 16 / 9).roundToDouble());
  }
  return Size(bubbleWidth, (bubbleWidth * 9 / 16).roundToDouble());
}

/// TikTok's frame, bigger than the other portrait ones: 9:16 across the
/// [maxWidth] its card really has, until it's [_tikTokMaxHeightFactor] of the
/// screen tall. A short phone still gets at least the usual portrait width;
/// a window wider than it's tall goes by its height alone.
Size tikTokMediaSize(BuildContext context, {required double maxWidth}) {
  final window = MediaQuery.sizeOf(context);
  final byHeight = window.height * _tikTokMaxHeightFactor * 9 / 16;
  final wanted = window.height > window.width ? math.max(byHeight, _portraitMaxWidth) : byHeight;
  final width = math.min(wanted, maxWidth).floorToDouble();
  return Size(width, (width * 16 / 9).roundToDouble());
}

/// Rounded, except for a card that runs edge to edge across the screen.
BorderRadius previewRadius(BuildContext context, Size size) =>
    size.width < MediaQuery.sizeOf(context).width ? BorderRadius.circular(12) : BorderRadius.zero;

/// The source row under the media: which platform, and how to open it there.
class PreviewSource {
  const PreviewSource({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.appName,
  });

  final IconData icon;
  final Color iconColor;

  /// Author or domain, e.g. "youtube.com".
  final String label;

  /// For "Open in YouTube".
  final String appName;
}

/// The chrome every platform's card shares (RN `VideoCardFrame`): the media
/// area with thumbnail and play badge or the live [player], a close button,
/// and the title/source row that opens the post in its app.
class VideoCardFrame extends StatefulWidget {
  const VideoCardFrame({
    super.key,
    required this.target,
    required this.size,
    required this.title,
    required this.source,
    required this.playLabel,
    required this.onPlay,
    this.player,
    this.onClose,
    this.thumbnails = const [],
    this.playIcon = PhosphorIconsFill.play,
    this.loading = false,
  });

  final PreviewTarget target;
  final Size size;
  final String title;
  final PreviewSource source;
  final String playLabel;
  final VoidCallback onPlay;

  /// Shown instead of the thumbnail while not null.
  final Widget? player;

  /// Null when the player has its own controls a close button would cover.
  final VoidCallback? onClose;

  /// Tried in order; the platform logo shows when none loads.
  final List<String> thumbnails;

  /// A post that may be a photo shouldn't promise a video.
  final IconData playIcon;
  final bool loading;

  @override
  State<VideoCardFrame> createState() => _VideoCardFrameState();
}

class _VideoCardFrameState extends State<VideoCardFrame> {
  int _thumbnail = 0;

  @override
  void didUpdateWidget(VideoCardFrame old) {
    super.didUpdateWidget(old);
    if (old.thumbnails.join() != widget.thumbnails.join()) _thumbnail = 0;
  }

  void _thumbnailFailed() {
    if (mounted) setState(() => _thumbnail++);
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    final player = widget.player;
    return Container(
      width: widget.size.width,
      margin: EdgeInsets.only(bottom: target.hasTextBelow ? 6 : 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: previewRadius(context, widget.size),
        // The own bubble is brand pink, so the card needs its own darker ground.
        color: target.isOwn
            ? ChummePalette.black.withValues(alpha: 0.3)
            : ChummePalette.white.withValues(alpha: 0.06),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: widget.size.width,
            height: widget.size.height,
            color: ChummePalette.black,
            child: player != null ? _live(player) : _idle(),
          ),
          _SourceRow(target: target, title: widget.title, source: widget.source),
        ],
      ),
    );
  }

  Widget _live(Widget player) => Stack(
    fit: StackFit.expand,
    children: [
      player,
      if (widget.onClose != null)
        Positioned(
          top: 6,
          right: 6,
          child: Semantics(
            button: true,
            label: 'Close video',
            child: GestureDetector(
              onTap: widget.onClose,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: ChummePalette.black.withValues(alpha: 0.6),
                  shape: BoxShape.circle,
                ),
                child: const Icon(PhosphorIconsBold.x, size: 14, color: ChummePalette.white),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _idle() {
    final thumbnail = _thumbnail < widget.thumbnails.length ? widget.thumbnails[_thumbnail] : null;
    return Semantics(
      button: true,
      label: widget.playLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.loading ? null : widget.onPlay,
        onLongPress: widget.target.onLongPress,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (thumbnail != null)
              Image.network(
                thumbnail,
                key: ValueKey(thumbnail),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) {
                  WidgetsBinding.instance.addPostFrameCallback((_) => _thumbnailFailed());
                  return const SizedBox.shrink();
                },
              )
            else
              PreviewPlaceholderIcon(widget.source.icon),
            Center(
              child: _PlayBadge(icon: widget.playIcon, loading: widget.loading),
            ),
          ],
        ),
      ),
    );
  }
}

/// The platform logo, faint, on the dark media ground.
class PreviewPlaceholderIcon extends StatelessWidget {
  const PreviewPlaceholderIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) =>
      Center(child: Icon(icon, size: 36, color: ChummePalette.white.withValues(alpha: 0.35)));
}

class _PlayBadge extends StatelessWidget {
  const _PlayBadge({required this.icon, required this.loading});

  final IconData icon;
  final bool loading;

  @override
  Widget build(BuildContext context) => Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(
      color: ChummePalette.black.withValues(alpha: 0.55),
      shape: BoxShape.circle,
      border: Border.all(color: ChummePalette.white.withValues(alpha: 0.25)),
    ),
    child: loading
        ? const Padding(padding: EdgeInsets.all(12), child: PreviewSpinner())
        : Icon(icon, size: 20, color: ChummePalette.white),
  );
}

/// Small white spinner used inside preview media.
class PreviewSpinner extends StatelessWidget {
  const PreviewSpinner({super.key});

  @override
  Widget build(BuildContext context) =>
      const CircularProgressIndicator(strokeWidth: 2, color: ChummePalette.white);
}

/// Title and source; the whole block opens the post in its app.
class _SourceRow extends StatelessWidget {
  const _SourceRow({required this.target, required this.title, required this.source});

  final PreviewTarget target;
  final String title;
  final PreviewSource source;

  @override
  Widget build(BuildContext context) {
    final muted = ChummePalette.white.withValues(alpha: 0.55);
    return Semantics(
      link: true,
      label: '$title, ${source.label}. Open in ${source.appName}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => openExternally(target.url),
        onLongPress: target.onLongPress,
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
                  color: ChummePalette.white,
                  fontSize: ChummeType.bodySm,
                  fontWeight: FontWeight.w600,
                  height: 17 / 13,
                ),
              ),
              Row(
                spacing: 5,
                children: [
                  Icon(source.icon, size: 12, color: source.iconColor),
                  Expanded(
                    child: Text(
                      source.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: ChummeType.caption, color: muted),
                    ),
                  ),
                  Icon(PhosphorIconsRegular.arrowSquareOut, size: 14, color: muted),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
