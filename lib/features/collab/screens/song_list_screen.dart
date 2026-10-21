import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../community/widgets/community_state_view.dart';
import '../data/music_models.dart';
import '../data/studio_repository.dart';
import '../providers/library_providers.dart';
import '../providers/song_durations.dart';
import '../widgets/artwork.dart';

/// Choose the songs for a room. Port of RN `app/(tabs)/collaboration/
/// song-list.tsx` + `SongListScreen`.
///
/// With a [roomId] it tells the room the first pick is the active song and
/// opens the karaoke screen as the host, with the other picks to be queued once
/// it has joined the room. Without one there's no room to pick for yet (RN goes
/// to Create Room, which isn't ported), so Done just confirms the picks.
///
/// Not ported: the Upload button (song upload).
class SongListScreen extends ConsumerStatefulWidget {
  const SongListScreen({super.key, this.roomId, this.inviteCode});

  final String? roomId;
  final String? inviteCode;

  @override
  ConsumerState<SongListScreen> createState() => _SongListScreenState();
}

class _SongListScreenState extends ConsumerState<SongListScreen> {
  final _search = TextEditingController();
  final List<Track> _picked = [];
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _isPicked(Track t) => _picked.any((p) => p.id == t.id);

  void _toggle(Track track) => setState(() {
    _isPicked(track) ? _picked.removeWhere((p) => p.id == track.id) : _picked.add(track);
  });

  Future<void> _done() async {
    if (_picked.isEmpty) return;
    final first = _picked.first;
    final roomId = widget.roomId;

    if (roomId == null || roomId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _picked.length == 1
                ? '“${first.title}” picked. Start a room to sing it.'
                : '${_picked.length} songs picked. Start a room to sing them.',
          ),
        ),
      );
      return;
    }

    // Best effort, like RN: the lobby doesn't depend on the room hearing it.
    try {
      await ref.read(studioSocketProvider).selectSong(studioId: roomId, musicId: first.id);
    } on Object catch (e) {
      Log.warn('[Collab] Failed to persist song selection via socket: $e');
    }
    if (!mounted) return;
    await context.push(
      Routes.lyricsRecordingLocation(
        studioId: roomId,
        songId: first.id,
        keyPassword: widget.inviteCode,
        // The first pick is the active song; the rest queue behind it.
        queueSongIds: [for (final t in _picked.skip(1)) t.id],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final songs = ref.watch(songListProvider);
    final q = _query.trim().toLowerCase();

    List<Track> filter(List<Track> all) => q.isEmpty
        ? all
        : all
              .where(
                (s) => s.title.toLowerCase().contains(q) || s.artistLabel.toLowerCase().contains(q),
              )
              .toList();

    final shown = songs.maybeWhen(data: filter, orElse: () => const <Track>[]);

    return Scaffold(
      body: ChummeAmbientBackground(
        child: SafeArea(
          child: Column(
            children: [
              _Header(
                pickedCount: _picked.length,
                roomCode: widget.inviteCode,
                onBack: () => context.pop(),
              ),
              if (_picked.isNotEmpty) _PickedStrip(picked: _picked, onRemove: _toggle),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ChummeSpace.s5,
                  ChummeSpace.s4,
                  ChummeSpace.s5,
                  ChummeSpace.s3,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _search,
                      onChanged: (v) => setState(() => _query = v),
                      autocorrect: false,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search songs or artists...',
                        isDense: true,
                        prefixIcon: Icon(
                          PhosphorIconsBold.magnifyingGlass,
                          size: 18,
                          color: c.textMuted,
                        ),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: Icon(PhosphorIconsBold.x, size: 14, color: c.textMuted),
                                onPressed: () => setState(() {
                                  _search.clear();
                                  _query = '';
                                }),
                              ),
                      ),
                    ),
                    const SizedBox(height: ChummeSpace.s2),
                    Text(
                      '${shown.length} ${shown.length == 1 ? 'song' : 'songs'} available',
                      style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  color: c.brandPrimary,
                  onRefresh: () =>
                      ref.refresh(songListProvider.future).then((_) {}, onError: (_) {}),
                  child: songs.when(
                    loading: () =>
                        const _Scrollable(child: Center(child: CircularProgressIndicator())),
                    error: (e, _) => _Scrollable(
                      child: CommunityStateView(
                        icon: PhosphorIconsFill.warningCircle,
                        title: 'Something went wrong',
                        subtitle: e is ApiException ? e.message : 'Failed to load songs',
                        onRetry: () => ref.invalidate(songListProvider),
                      ),
                    ),
                    data: (_) => shown.isEmpty
                        ? const _Scrollable(
                            child: CommunityStateView(
                              icon: PhosphorIconsBold.magnifyingGlass,
                              title: 'No songs found',
                              subtitle: 'Try a different search term',
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(
                              ChummeSpace.s5,
                              0,
                              ChummeSpace.s5,
                              ChummeSpace.s5,
                            ),
                            itemCount: shown.length,
                            separatorBuilder: (_, _) => const SizedBox(height: ChummeSpace.s2),
                            itemBuilder: (context, i) => _SongRow(
                              song: shown[i],
                              picked: _isPicked(shown[i]),
                              onToggle: () => _toggle(shown[i]),
                            ),
                          ),
                  ),
                ),
              ),
              if (_picked.isNotEmpty) _DoneFooter(count: _picked.length, onPressed: _done),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lets a state view sit inside a [RefreshIndicator], which needs something
/// scrollable to pull on.
class _Scrollable extends StatelessWidget {
  const _Scrollable({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: SizedBox(height: box.maxHeight, child: child),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.pickedCount, required this.roomCode, required this.onBack});

  final int pickedCount;
  final String? roomCode;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s5),
            child: Row(
              children: [
                ChummeIconButton(
                  size: 36,
                  semanticLabel: 'Go back',
                  onPressed: onBack,
                  icon: const Icon(PhosphorIconsBold.caretLeft),
                ),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Choose Songs', style: t.titleSmall),
                      if (pickedCount > 0)
                        Text(
                          '$pickedCount selected',
                          style: t.bodySmall?.copyWith(color: c.textSecondary, fontSize: 12),
                        ),
                    ],
                  ),
                ),
                // Keeps the title centred.
                const SizedBox(width: 36),
              ],
            ),
          ),
        ),
        if (roomCode != null && roomCode!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.brandPrimary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.brandPrimary.withValues(alpha: 0.2)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: ChummeSpace.s2,
                  children: [
                    Text(
                      'Room Code:',
                      style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 12),
                    ),
                    Text(roomCode!, style: t.labelMedium?.copyWith(color: c.pink500, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The picks so far, as small covers in queue order. RN "Picked Songs".
class _PickedStrip extends StatelessWidget {
  const _PickedStrip({required this.picked, required this.onRemove});

  final List<Track> picked;
  final ValueChanged<Track> onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ChummePalette.grey950.withValues(alpha: 0.8),
        border: Border(bottom: BorderSide(color: c.hairlineFaint)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ChummeSpace.s5,
              vertical: ChummeSpace.s4,
            ),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: c.pink500, shape: BoxShape.circle),
                  child: Icon(PhosphorIconsBold.check, size: 14, color: c.textPrimary),
                ),
                const SizedBox(width: ChummeSpace.s2),
                Expanded(child: Text('Picked Songs', style: t.labelLarge)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.brandPrimary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(ChummeRadius.pill),
                    border: Border.all(color: c.brandPrimary.withValues(alpha: 0.2)),
                  ),
                  child: Text('${picked.length}', style: t.labelMedium?.copyWith(color: c.pink500)),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 128 + ChummeSpace.s4,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s4),
              itemCount: picked.length,
              separatorBuilder: (_, _) => const SizedBox(width: ChummeSpace.s2),
              itemBuilder: (context, i) {
                final song = picked[i];
                return SizedBox.square(
                  dimension: 128,
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.brandPrimary.withValues(alpha: 0.3), width: 2),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Artwork(
                            imageUrl: song.coverUrl,
                            size: 128,
                            radius: 0,
                            fallbackKey: song.title,
                          ),
                          Positioned(
                            top: 8,
                            left: 8,
                            child: _Badge(color: c.pink500, child: Text('${i + 1}')),
                          ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Semantics(
                              button: true,
                              label: 'Remove ${song.title} from selection',
                              excludeSemantics: true,
                              child: GestureDetector(
                                onTap: () => onRemove(song),
                                child: _Badge(
                                  color: ChummePalette.black.withValues(alpha: 0.6),
                                  child: const Icon(PhosphorIconsBold.x, size: 12),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    ChummePalette.black.withValues(alpha: 0),
                                    ChummePalette.black.withValues(alpha: 0.8),
                                    c.bgApp,
                                  ],
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      song.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.labelMedium?.copyWith(fontSize: 12),
                                    ),
                                    Text(
                                      song.artistLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.bodySmall?.copyWith(
                                        color: c.textPrimary.withValues(alpha: 0.6),
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: DefaultTextStyle.merge(
      style: Theme.of(context).textTheme.labelMedium!,
      child: IconTheme.merge(
        data: IconThemeData(color: context.chumme.colors.textPrimary),
        child: child,
      ),
    ),
  );
}

class _SongRow extends ConsumerWidget {
  const _SongRow({required this.song, required this.picked, required this.onToggle});

  final Track song;
  final bool picked;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final brand = chumme.fills.brandBtn;
    // Read from the file when the server has none on record.
    final seconds = trackSeconds(ref, song);

    final (difficultyColor, difficultyLabel) = switch (song.difficulty) {
      SongDifficulty.easy => (ChummePalette.mint400, 'Easy'),
      SongDifficulty.medium => (ChummePalette.yellow400, 'Medium'),
      SongDifficulty.hard => (ChummePalette.coral400, 'Hard'),
    };

    return Semantics(
      checked: picked,
      inMutuallyExclusiveGroup: false,
      label: '${song.title}${song.artistLabel.isEmpty ? '' : ' by ${song.artistLabel}'}',
      excludeSemantics: true,
      onTap: onToggle,
      child: Material(
        color: picked ? brand.withValues(alpha: 0.15) : c.textPrimary.withValues(alpha: 0.02),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: picked ? brand.withValues(alpha: 0.5) : c.hairlineFaint),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onToggle,
          child: Stack(
            children: [
              if (picked) const Positioned(right: 0, top: 0, bottom: 0, child: _PickedWaveform()),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  spacing: 12,
                  children: [
                    Stack(
                      children: [
                        Artwork(
                          imageUrl: song.coverUrl,
                          size: 64,
                          radius: 12,
                          fallbackKey: song.title,
                        ),
                        if (picked)
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: brand.withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: _Badge(
                                  color: c.pink500,
                                  child: const Icon(PhosphorIconsBold.check, size: 12),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.titleSmall?.copyWith(
                              fontSize: 14,
                              color: picked ? c.pink300 : c.textPrimary,
                            ),
                          ),
                          Text(
                            song.artistLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 12),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            spacing: ChummeSpace.s2,
                            children: [
                              _Tag(
                                color: c.textPrimary.withValues(alpha: 0.05),
                                label: seconds == null ? '--:--' : formatSeconds(seconds),
                                labelColor: c.textSecondary,
                                icon: PhosphorIconsBold.clock,
                                iconColor: brand,
                              ),
                              _Tag(
                                color: difficultyColor.withValues(alpha: 0.1),
                                label: difficultyLabel,
                                labelColor: difficultyColor,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    AnimatedContainer(
                      duration: ChummeMotion.state,
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: picked ? c.pink500 : null,
                        border: Border.all(
                          color: picked ? c.pink500 : c.textPrimary.withValues(alpha: 0.2),
                          width: 2,
                        ),
                      ),
                      child: picked
                          ? Icon(PhosphorIconsBold.check, size: 10, color: c.textPrimary)
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({
    required this.color,
    required this.label,
    required this.labelColor,
    this.icon,
    this.iconColor,
  });

  final Color color;
  final String label;
  final Color labelColor;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (icon != null) Icon(icon, size: 10, color: iconColor),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: labelColor, fontSize: 10),
          ),
        ],
      ),
    ),
  );
}

/// Faint bars behind a picked row.
class _PickedWaveform extends StatelessWidget {
  const _PickedWaveform();

  static const _heights = [0.3, 0.6, 0.4, 0.8, 0.5, 0.7, 0.4, 0.9];

  @override
  Widget build(BuildContext context) {
    final color = context.chumme.colors.pink500;
    return ExcludeSemantics(
      child: Opacity(
        opacity: 0.15,
        child: SizedBox(
          width: 96,
          child: LayoutBuilder(
            builder: (context, box) => Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 2,
              children: [
                for (final h in _heights)
                  Container(
                    width: 2,
                    height: box.maxHeight * h,
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DoneFooter extends StatelessWidget {
  const _DoneFooter({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final label = 'Done ($count ${count == 1 ? 'Song' : 'Songs'})';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ChummePalette.grey950.withValues(alpha: 0.95),
        border: Border(top: BorderSide(color: c.hairlineFaint)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ChummeSpace.s4)
            .copyWith(left: ChummeSpace.s5, right: ChummeSpace.s5),
        child: Semantics(
          button: true,
          label: 'Done. $count ${count == 1 ? 'song' : 'songs'} selected',
          excludeSemantics: true,
          child: Material(
            color: chumme.fills.brandBtn,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox(
                height: 56,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: ChummeSpace.s2,
                  children: [
                    Icon(PhosphorIconsBold.check, size: 20, color: c.textOnBrand),
                    Text(label, style: t.titleMedium?.copyWith(color: c.textOnBrand)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
