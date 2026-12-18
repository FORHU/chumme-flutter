import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/link_preview.dart';
import '../data/link_preview_repository.dart';
import '../data/meta_embed.dart';
import '../data/web_preview.dart';

/// A web page's share card, by link: the same article posted twice is one
/// request. Kept once the page answered; a network failure retries.
final webPreviewProvider = FutureProvider.autoDispose.family<WebPreview?, String>((ref, url) async {
  final preview = await ref.watch(linkPreviewRepositoryProvider).web(url);
  if (preview != null) ref.keepAlive();
  return preview;
});

/// Preview metadata per link, shared by every bubble showing it: the same
/// video pasted twice is one request. A result is kept for the session once
/// it's an answer (RN keeps the same in-memory maps); a network blip or rate
/// limit is dropped with the last card, so the next one retries.

/// By video id, so youtu.be, watch and /shorts links share one lookup.
final youTubePreviewProvider = FutureProvider.autoDispose.family<YouTubePreview?, String>((
  ref,
  videoId,
) async {
  final preview = await ref.watch(linkPreviewRepositoryProvider).youtube(videoId);
  if (preview != null) ref.keepAlive();
  return preview;
});

/// By pasted URL: a share link has no id until it's expanded.
final tikTokPreviewProvider = FutureProvider.autoDispose.family<TikTokPreview, String>((
  ref,
  url,
) async {
  final preview = await ref.watch(linkPreviewRepositoryProvider).tiktok(url);
  if (preview.resolved) ref.keepAlive();
  return preview;
});

/// Meta's embed markup at [metaNaturalWidth]. Instagram's oEmbed terms allow
/// the response only for showing the embed, so it lives in memory only.
final metaEmbedProvider = FutureProvider.autoDispose.family<MetaEmbedResult, MetaLink>((
  ref,
  link,
) async {
  final result = await ref.watch(linkPreviewRepositoryProvider).metaEmbed(link, metaNaturalWidth);
  if (result.html != null) ref.keepAlive();
  return result;
});
