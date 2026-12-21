import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/tokens.dart';
import '../../data/link_preview.dart';
import '../../data/meta_embed.dart';
import '../../providers/inline_video.dart';
import '../../providers/link_previews.dart';
import '../feed_media_size.dart';
import '../inline_autoplay.dart';
import 'embed_web_view.dart';
import 'meta_preview_card.dart';
import 'tiktok_player.dart';
import 'video_card_frame.dart';
import 'youtube_inline_player.dart';

/// Inline video preview inside a chat bubble. Port of RN `LinkPreviewCard.tsx`.
///
/// YouTube (incl. Shorts) and TikTok show thumbnail and title, and the
/// platform's real player on tap. Instagram and Facebook show Meta's own live
/// embed ([MetaPreviewCard]). Renders nothing for a URL it can't preview.
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({super.key, required this.target});

  final PreviewTarget target;

  @override
  Widget build(BuildContext context) {
    final url = target.url;
    if (parseYouTubeLink(url) case final link?) return _YouTubeCard(target: target, link: link);
    if (parseMetaLink(url) case final link?) return MetaPreviewCard(target: target, link: link);
    if (videoPlatformOf(url) == VideoPlatform.tiktok) return _TikTokCard(target: target);
    return const SizedBox.shrink();
  }
}

/// One bubble's view of the single inline player (RN `useInlinePlayback`):
/// whether it's this bubble's, whether a voice note has silenced it, and
/// open/close.
({bool active, bool silenced, VoidCallback play, VoidCallback stop}) _playback(
  WidgetRef ref,
  String messageId,
) {
  final notifier = ref.read(inlineVideoProvider.notifier);
  return (
    active: ref.watch(inlineVideoProvider) == messageId,
    silenced: ref.watch(inlineVideoSilencedProvider),
    play: () => notifier.play(messageId),
    stop: () => notifier.stop(messageId),
  );
}

/// Autoplays while it's the video most in view: the thumbnail gives way to
/// YouTube's player, and comes back once it's scrolled away.
class _YouTubeCard extends ConsumerWidget {
  const _YouTubeCard({required this.target, required this.link});

  final PreviewTarget target;
  final YouTubeLink link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preview = ref.watch(youTubePreviewProvider(link.videoId)).value;
    final playback = _playback(ref, target.messageId);
    final thumbs = youtubeThumbnailUrls(link.videoId);
    final title = preview?.title;

    return InlineAutoplay(
      messageId: target.messageId,
      builder: (context, {required autoplaying, required hold}) {
        void close() {
          hold();
          playback.stop();
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final size = feedMediaSize(
              context,
              maxWidth: constraints.maxWidth,
              aspectRatio: link.isShort ? 9 / 16 : 16 / 9,
              maxHeight: target.maxMediaHeight,
            );
            return VideoCardFrame(
              target: target,
              size: size,
              title: title ?? (link.isShort ? 'YouTube Short' : 'YouTube video'),
              source: PreviewSource(
                icon: PhosphorIconsFill.youtubeLogo,
                iconColor: ChummePalette.pureRed,
                label: preview?.author ?? 'youtube.com',
                appName: 'YouTube',
              ),
              thumbnails: [thumbs.preferred, thumbs.fallback],
              playLabel: title != null ? 'Play $title' : 'Play YouTube video',
              onPlay: playback.play,
              onClose: close,
              player: playback.active || autoplaying
                  ? YouTubeInlinePlayer(
                      videoId: link.videoId,
                      aspectRatio: size.aspectRatio,
                      silenced: playback.silenced,
                      onEnded: close,
                    )
                  : null,
            );
          },
        );
      },
    );
  }
}

/// A TikTok video is shown as TikTok's own player, resting on its first frame
/// until it's the video most in view, and played in place: TikTok's oEmbed has no thumbnail any more, so a card of
/// our own would be a black box. The player is a WebView, so it takes one of
/// the [maxLiveMetaPreviews] live-embed slots; without one (or for a photo
/// post, or a share link still expanding) the card is the placeholder frame.
class _TikTokCard extends ConsumerStatefulWidget {
  const _TikTokCard({required this.target});

  final PreviewTarget target;

  @override
  ConsumerState<_TikTokCard> createState() => _TikTokCardState();
}

class _TikTokCardState extends ConsumerState<_TikTokCard> {
  /// Read in [initState], not on first use: that can be [dispose], where `ref`
  /// throws, and a throw there breaks every other card removed that frame.
  late final MetaInlineSlots _slots;

  String get _id => widget.target.messageId;

  @override
  void initState() {
    super.initState();
    _slots = ref.read(metaInlineSlotsProvider.notifier);
  }

  @override
  void dispose() {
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

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    final url = target.url;
    final lookup = ref.watch(tikTokPreviewProvider(url));
    final preview = lookup.value;
    final playback = _playback(ref, target.messageId);
    final isPhoto = preview?.isPhoto ?? isTikTokPhoto(url);
    final videoId = isPhoto ? null : (preview?.videoId ?? parseTikTokId(url));
    final title = preview?.title;

    final holders = ref.watch(metaInlineSlotsProvider);
    final hasSlot = holders.contains(_id);
    if (videoId != null && !hasSlot && holders.length < maxLiveMetaPreviews) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _slots.acquire(_id);
      });
    }

    // One size for the live player and the placeholder, so the card doesn't
    // jump when one takes over from the other.
    Widget card(Size size, {required bool autoplaying, required VoidCallback hold}) {
      void ended() {
        hold();
        playback.stop();
      }

      if (videoId != null && hasSlot) {
        return Semantics(
          label: title != null ? 'TikTok video: $title' : 'TikTok video',
          child: GestureDetector(
            onLongPress: target.onLongPress,
            child: Container(
              width: size.width,
              height: size.height,
              margin: EdgeInsets.only(bottom: target.hasTextBelow ? 6 : 0),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: ChummePalette.black,
                borderRadius: previewRadius(context, size),
              ),
              child: TikTokPlayer(
                key: ValueKey(videoId),
                videoId: videoId,
                autoplay: false,
                silenced: playback.silenced,
                active: playback.active || autoplaying,
                onPlaying: playback.play,
                onEnded: ended,
              ),
            ),
          ),
        );
      }

      return VideoCardFrame(
        target: target,
        size: size,
        title: title ?? (isPhoto ? 'TikTok photo' : 'TikTok video'),
        source: PreviewSource(
          icon: PhosphorIconsFill.tiktokLogo,
          iconColor: ChummePalette.white,
          label: preview?.author ?? 'tiktok.com',
          appName: 'TikTok',
        ),
        thumbnails: [?preview?.thumbnailUrl],
        // A photo post isn't a video: no play promise, and it opens in TikTok.
        playIcon: isPhoto ? PhosphorIconsRegular.image : PhosphorIconsFill.play,
        // Still expanding a share link: nothing to play yet.
        loading: lookup.isLoading && videoId == null && !isPhoto,
        playLabel: isPhoto
            ? 'Open TikTok photo post in TikTok'
            : (title != null ? 'Play $title' : 'Play TikTok video'),
        // A photo post, or a share link that never expanded, can't be embedded.
        onPlay: videoId != null ? playback.play : () => openExternally(url),
        onClose: ended,
        player: (playback.active || autoplaying) && videoId != null
            ? TikTokPlayer(videoId: videoId, silenced: playback.silenced, onEnded: ended)
            : null,
      );
    }

    return InlineAutoplay(
      messageId: _id,
      enabled: videoId != null,
      builder: (context, {required autoplaying, required hold}) => LayoutBuilder(
        builder: (context, constraints) => card(
          feedMediaSize(
            context,
            maxWidth: constraints.maxWidth,
            aspectRatio: 9 / 16,
            maxHeight: target.maxMediaHeight,
          ),
          autoplaying: autoplaying,
          hold: hold,
        ),
      ),
    );
  }
}
