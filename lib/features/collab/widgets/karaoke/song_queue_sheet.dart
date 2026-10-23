import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../core/logging/logger.dart';
import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/music_models.dart';
import '../../data/music_repository.dart';
import '../../data/studio_events.dart';
import '../../data/studio_repository.dart';
import '../../providers/karaoke_controller.dart';
import '../../providers/karaoke_state.dart';
import '../artwork.dart';

/// The song playing, for the queue's "Now playing" row.
class ActiveSong {
  const ActiveSong({required this.id, required this.title, required this.artist, this.coverUrl});

  final String id;
  final String title;
  final String artist;
  final String? coverUrl;
}

/// The room's song queue as a bottom sheet: what's playing, what's next, and
/// (for singers and the host) a way to add songs. The host can remove songs and
/// play the next one. RN `SongQueueSheet`.
Future<void> showSongQueueSheet(BuildContext context, {required KaraokeArgs args}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _SongQueueSheet(args: args),
    );

class _SongQueueSheet extends ConsumerStatefulWidget {
  const _SongQueueSheet({required this.args});

  final KaraokeArgs args;

  @override
  ConsumerState<_SongQueueSheet> createState() => _SongQueueSheetState();
}

class _SongQueueSheetState extends ConsumerState<_SongQueueSheet> {
  bool _searching = false;

  @override
  Widget build(BuildContext context) {
    final provider = karaokeControllerProvider(widget.args);
    final controller = ref.read(provider.notifier);
    final state = ref.watch(provider);
    final song = state.song;
    final host = state.role == StudioRole.producer;
    final canAdd = state.role != StudioRole.listener;

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: _searching
            ? _QueueSongSearch(
                queue: state.queue,
                onBack: () => setState(() => _searching = false),
                onAdd: (musicId) {
                  controller.queueSong(musicId);
                  setState(() => _searching = false);
                },
              )
            : _QueueList(
                queue: state.queue,
                activeSong: song == null
                    ? null
                    : ActiveSong(
                        id: song.id,
                        title: song.title,
                        artist: song.artist,
                        coverUrl: song.coverUrl,
                      ),
                canManage: host,
                canAddSongs: canAdd,
                hasRequestedSinger: state.hasRequestedSinger,
                onOpenSearch: () => setState(() => _searching = true),
                onRemove: controller.removeQueued,
                onPlayNext: () {
                  controller.playNext();
                  Navigator.of(context).pop();
                },
                onRequestSinger: controller.requestSinger,
              ),
      ),
    );
  }
}

/// RN `RequestSingerButton`: how a listener, who can't add songs, asks to.
class _RequestSingerButton extends StatelessWidget {
  const _RequestSingerButton({required this.requested, required this.onPressed});

  final bool requested;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    if (requested) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        spacing: ChummeSpace.s2,
        children: [
          Icon(
            PhosphorIconsBold.clock,
            size: 20,
            color: ChummePalette.indigo400.withValues(alpha: 0.6),
          ),
          Text('Request Sent', style: t.titleSmall?.copyWith(color: c.textSecondary)),
        ],
      );
    }
    return ChummeButton(
      label: '✋ Request to Sing',
      variant: ChummeButtonVariant.secondary,
      semanticLabel: 'Request to sing',
      onPressed: onPressed,
    );
  }
}

class _QueueList extends StatelessWidget {
  const _QueueList({
    required this.queue,
    required this.activeSong,
    required this.canManage,
    required this.canAddSongs,
    required this.hasRequestedSinger,
    required this.onOpenSearch,
    required this.onRemove,
    required this.onPlayNext,
    required this.onRequestSinger,
  });

  final List<QueueItem> queue;
  final ActiveSong? activeSong;
  final bool canManage;
  final bool canAddSongs;
  final bool hasRequestedSinger;
  final VoidCallback onOpenSearch;
  final ValueChanged<int> onRemove;
  final VoidCallback onPlayNext;
  final VoidCallback onRequestSinger;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final active = activeSong;

    final requestButton = _RequestSingerButton(
      requested: hasRequestedSinger,
      onPressed: onRequestSinger,
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s5),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Song Queue (${queue.length})',
                    style: t.titleLarge?.copyWith(fontSize: 18),
                  ),
                ),
              ),
              if (canAddSongs)
                ChummeButton(
                  label: '+ Add',
                  size: ChummeButtonSize.sm,
                  semanticLabel: 'Add a song to the queue',
                  onPressed: onOpenSearch,
                ),
            ],
          ),
        ),
        const SizedBox(height: ChummeSpace.s3),
        if (queue.isEmpty && active == null)
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: ChummeSpace.s3,
                children: [
                  Icon(PhosphorIconsRegular.musicNotes, size: 40, color: c.textMuted),
                  Text('No songs in queue', style: t.bodyMedium?.copyWith(color: c.textSecondary)),
                  if (canAddSongs)
                    ChummeButton(
                      label: 'Add a Song',
                      semanticLabel: 'Add a song to the queue',
                      onPressed: onOpenSearch,
                    )
                  else
                    requestButton,
                ],
              ),
            ),
          )
        else ...[
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s5),
              itemCount: queue.length + (active == null ? 0 : 1),
              itemBuilder: (_, i) {
                if (active != null && i == 0) return _NowPlaying(song: active);
                final index = active == null ? i : i - 1;
                final item = queue[index];
                return _QueueRow(
                  leading: Text(
                    '${index + 1}',
                    textAlign: TextAlign.center,
                    style: t.bodySmall?.copyWith(color: c.textMuted),
                  ),
                  coverUrl: item.cover,
                  fallbackKey: item.musicId,
                  title: item.title,
                  artist: item.artist,
                  extra: 'Added by ${item.queuedByName}',
                  trailing: canManage
                      ? IconButton(
                          tooltip: 'Remove ${item.title} from queue',
                          onPressed: () => onRemove(index),
                          icon: const Icon(
                            PhosphorIconsFill.xCircle,
                            size: 22,
                            color: ChummePalette.coral400,
                          ),
                        )
                      : null,
                );
              },
            ),
          ),
          if (canManage)
            Padding(
              padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, ChummeSpace.s2, ChummeSpace.s5, 0),
              child: SizedBox(
                width: double.infinity,
                child: ChummeButton(
                  label: 'Play Next',
                  semanticLabel: 'Play next song in queue',
                  onPressed: onPlayNext,
                ),
              ),
            ),
          if (!canAddSongs)
            Padding(
              padding: const EdgeInsets.only(top: ChummeSpace.s3),
              child: requestButton,
            ),
        ],
      ],
    );
  }
}

class _NowPlaying extends StatelessWidget {
  const _NowPlaying({required this.song});

  final ActiveSong song;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: ChummeSpace.s3),
      padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.hairlineFaint)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('NOW PLAYING', style: t.labelMedium?.copyWith(color: c.brandPrimary)),
          const SizedBox(height: ChummeSpace.s3),
          _QueueRow(
            leading: Icon(PhosphorIconsFill.speakerHigh, size: 18, color: c.brandPrimary),
            coverUrl: song.coverUrl,
            fallbackKey: song.id,
            title: song.title,
            artist: song.artist,
            titleColor: c.brandPrimary,
          ),
        ],
      ),
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.leading,
    required this.coverUrl,
    required this.fallbackKey,
    required this.title,
    required this.artist,
    this.extra,
    this.trailing,
    this.titleColor,
  });

  final Widget leading;
  final String? coverUrl;
  final String fallbackKey;
  final String title;
  final String artist;
  final String? extra;
  final Widget? trailing;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s2),
      child: Row(
        spacing: ChummeSpace.s3,
        children: [
          SizedBox(width: 20, child: Center(child: leading)),
          Artwork(imageUrl: coverUrl, size: 44, fallbackKey: fallbackKey),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall?.copyWith(color: titleColor ?? c.textPrimary),
                ),
                Text(
                  artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: c.textSecondary),
                ),
                if (extra != null)
                  Text(
                    extra!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall?.copyWith(fontSize: ChummeType.caption, color: c.textMuted),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// The "Add Song" panel: a search box and the songs, a page at a time. RN
/// `QueueSongSearch`.
class _QueueSongSearch extends ConsumerStatefulWidget {
  const _QueueSongSearch({required this.queue, required this.onBack, required this.onAdd});

  final List<QueueItem> queue;
  final VoidCallback onBack;
  final ValueChanged<String> onAdd;

  @override
  ConsumerState<_QueueSongSearch> createState() => _QueueSongSearchState();
}

class _QueueSongSearchState extends ConsumerState<_QueueSongSearch> {
  static const _pageSize = 20;
  static const _debounce = Duration(milliseconds: 400);

  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final List<Track> _songs = [];
  Timer? _timer;
  String _query = '';
  int _page = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;

  /// Bumped by every new search, so a slow answer to an old one is dropped.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 300) unawaited(_loadMore());
    });
    unawaited(_search(''));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    setState(() {});
    _timer?.cancel();
    _timer = Timer(_debounce, () => unawaited(_search(text)));
  }

  Future<void> _search(String text) async {
    final generation = ++_generation;
    setState(() {
      _query = text;
      _loading = true;
      _hasMore = true;
      _page = 0;
      _songs.clear();
    });
    await _fetch(generation);
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    await _fetch(_generation, more: true);
  }

  Future<void> _fetch(int generation, {bool more = false}) async {
    if (more) setState(() => _loadingMore = true);
    try {
      final page = _page + 1;
      final songs = await ref
          .read(musicRepositoryProvider)
          .musics(page: page, limit: _pageSize, search: _query.trim());
      if (!mounted || generation != _generation) return;
      setState(() {
        _page = page;
        _songs.addAll(songs.where((s) => !_songs.contains(s)));
        _hasMore = songs.length >= _pageSize;
      });
    } on Object catch (e) {
      Log.warn('[Karaoke] Could not search songs: $e');
      if (mounted && generation == _generation) setState(() => _hasMore = false);
    } finally {
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final queued = widget.queue.map((q) => q.musicId).toSet();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Back to queue',
                onPressed: widget.onBack,
                icon: const Icon(PhosphorIconsBold.arrowLeft, size: 22),
              ),
              Semantics(
                header: true,
                child: Text('Add Song', style: t.titleLarge?.copyWith(fontSize: 18)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            ChummeSpace.s5,
            ChummeSpace.s1,
            ChummeSpace.s5,
            ChummeSpace.s2,
          ),
          child: TextField(
            controller: _controller,
            onChanged: _onChanged,
            autofocus: true,
            autocorrect: false,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search songs or artists...',
              isDense: true,
              prefixIcon: Icon(PhosphorIconsBold.magnifyingGlass, size: 18, color: c.textMuted),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(PhosphorIconsFill.xCircle, size: 18),
                      onPressed: () {
                        _controller.clear();
                        _onChanged('');
                      },
                    ),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const ChummeListSkeleton(
                  label: 'Loading songs',
                  leadingSize: 44,
                  leadingRadius: 8,
                  padding: EdgeInsets.symmetric(horizontal: ChummeSpace.s5),
                )
              : _songs.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: ChummeSpace.s3,
                    children: [
                      Icon(PhosphorIconsRegular.magnifyingGlass, size: 40, color: c.textMuted),
                      Text(
                        _query.trim().isEmpty ? 'No songs available' : 'No songs found',
                        style: t.bodyMedium?.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s5),
                  itemCount: _songs.length + (_loadingMore ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (i == _songs.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2, color: c.brandPrimary),
                        ),
                      );
                    }
                    final song = _songs[i];
                    final alreadyQueued = queued.contains(song.id);
                    return Semantics(
                      button: true,
                      enabled: !alreadyQueued,
                      label:
                          '${alreadyQueued ? 'Already queued: ' : 'Add to queue: '}${song.title} by ${song.artistName ?? 'Unknown Artist'}',
                      excludeSemantics: true,
                      child: InkWell(
                        onTap: alreadyQueued ? null : () => widget.onAdd(song.id),
                        child: Opacity(
                          opacity: alreadyQueued ? 0.4 : 1,
                          child: _QueueRow(
                            leading: const SizedBox.shrink(),
                            coverUrl: song.coverUrl,
                            fallbackKey: song.id,
                            title: song.title,
                            artist: song.artistName ?? 'Unknown Artist',
                            trailing: alreadyQueued
                                ? const Icon(
                                    PhosphorIconsFill.checkCircle,
                                    size: 22,
                                    color: ChummePalette.mint400,
                                  )
                                : Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: c.brandPrimary,
                                    ),
                                    child: Icon(
                                      PhosphorIconsBold.plus,
                                      size: 20,
                                      color: c.textOnBrand,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
