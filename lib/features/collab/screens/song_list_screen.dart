import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/error_message.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/debouncer.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/music_models.dart';
import '../providers/library_providers.dart';
import '../providers/song_durations.dart';
import '../widgets/artwork.dart';

/// Opens the song picker on [picked]. Resolves to the new picks, in play
/// order, or null if the user backed out.
Future<List<Track>?> pickSongs(BuildContext context, List<Track> picked) =>
    context.push<List<Track>>(Routes.collabSongList, extra: picked);

/// Choose the songs for a room, in play order: the first pick plays first.
/// Port of RN `app/(tabs)/collaboration/song-list.tsx` + `SongListScreen`.
///
/// A picker only: Start a room and the room-ready screen open it with
/// [pickSongs], and "Add N songs" hands the picks back to them. Picking for a
/// room that already exists happens there, not here.
///
/// Not ported: the Upload button. Songs are uploaded from the library's + menu.
class SongListScreen extends ConsumerStatefulWidget {
  const SongListScreen({super.key, this.initial = const []});

  /// The picks so far, kept in order.
  final List<Track> initial;

  @override
  ConsumerState<SongListScreen> createState() => _SongListScreenState();
}

class _SongListScreenState extends ConsumerState<SongListScreen> {
  final _search = TextEditingController();
  late final List<Track> _picked = List.of(widget.initial);
  String _query = '';
  final _debounce = Debouncer();

  @override
  void dispose() {
    _debounce.cancel();
    _search.dispose();
    super.dispose();
  }

  void _clearSearch() => setState(() {
    _debounce.cancel();
    _search.clear();
    _query = '';
  });

  bool _isPicked(Track t) => _picked.any((p) => p.id == t.id);

  void _toggle(Track track) => setState(() {
    _isPicked(track) ? _picked.removeWhere((p) => p.id == track.id) : _picked.add(track);
  });

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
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
              _Header(onBack: () => context.pop()),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ChummeSpace.s4,
                  ChummeSpace.s1,
                  ChummeSpace.s4,
                  ChummeSpace.s3,
                ),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => _debounce(() => setState(() => _query = v)),
                  autocorrect: false,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search songs or artists',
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
                            onPressed: _clearSearch,
                          ),
                  ),
                ),
              ),
              if (_picked.isNotEmpty) _PickedChips(picked: _picked, onRemove: _toggle),
              Expanded(
                child: RefreshIndicator(
                  color: c.brandPrimary,
                  onRefresh: () =>
                      ref.refresh(songListProvider.future).then((_) {}, onError: (_) {}),
                  child: songs.when(
                    loading: () => const ChummeListSkeleton(
                      label: 'Loading songs',
                      leadingSize: 52,
                      leadingRadius: 12,
                      card: true,
                      spacing: ChummeSpace.s2,
                      padding: EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                    ),
                    error: (e, _) => _Scrollable(
                      child: ChummeStateView(
                        icon: PhosphorIconsFill.warningCircle,
                        title: 'Something went wrong',
                        subtitle: errorMessage(e, fallback: 'Failed to load songs'),
                        onRetry: () => ref.invalidate(songListProvider),
                      ),
                    ),
                    data: (_) => shown.isEmpty
                        ? _Scrollable(
                            child: _query.trim().isEmpty
                                ? const ChummeStateView(
                                    icon: PhosphorIconsRegular.musicNotes,
                                    title: 'No songs yet',
                                  )
                                : ChummeNoResults(query: _query, onClear: _clearSearch),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(
                              ChummeSpace.s4,
                              0,
                              ChummeSpace.s4,
                              ChummeSpace.s4,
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
              _AddFooter(
                count: _picked.length,
                onPressed: () => context.pop(List<Track>.of(_picked)),
              ),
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
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s4, ChummeSpace.s4, ChummeSpace.s4, 12),
      child: Row(
        spacing: ChummeSpace.s2,
        children: [
          ChummeIconButton(
            semanticLabel: 'Go back',
            onPressed: onBack,
            icon: const Icon(PhosphorIconsBold.caretLeft),
          ),
          Expanded(
            child: Column(
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Pick songs',
                    style: t.titleMedium?.copyWith(fontSize: ChummeType.subtitle),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'First pick plays first',
                  style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: ChummeType.bodySm),
                ),
              ],
            ),
          ),
          // Keeps the title centred.
          const SizedBox(width: 44),
        ],
      ),
    );
  }
}

/// The picks so far, as numbered chips in play order. Each one's remove
/// target is a full 44px.
class _PickedChips extends StatelessWidget {
  const _PickedChips({required this.picked, required this.onRemove});

  final List<Track> picked;
  final ValueChanged<Track> onRemove;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      label: 'Picked songs',
      container: true,
      child: SizedBox(
        height: 44 + ChummeSpace.s4,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(ChummeSpace.s4, 0, ChummeSpace.s4, ChummeSpace.s4),
          itemCount: picked.length,
          separatorBuilder: (_, _) => const SizedBox(width: ChummeSpace.s2),
          itemBuilder: (context, i) {
            final song = picked[i];
            return Container(
              height: 44,
              padding: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(
                color: c.brandPrimary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: c.brandPrimary.withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: ChummeSpace.s2,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: chumme.fills.brandBtn, shape: BoxShape.circle),
                    child: Text(
                      '${i + 1}',
                      style: t.labelMedium?.copyWith(fontSize: ChummeType.bodySm),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodyMedium?.copyWith(
                        fontSize: ChummeType.body,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove ${song.title}',
                    onPressed: () => onRemove(song),
                    constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                    padding: EdgeInsets.zero,
                    icon: Icon(PhosphorIconsBold.x, size: 16, color: c.textSecondary),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SongRow extends ConsumerWidget {
  const _SongRow({required this.song, required this.picked, required this.onToggle});

  final Track song;
  final bool picked;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    // Read from the file when the server has none on record.
    final seconds = trackSeconds(ref, song);
    final difficulty = switch (song.difficulty) {
      SongDifficulty.easy => 'Easy',
      SongDifficulty.medium => 'Medium',
      SongDifficulty.hard => 'Hard',
    };
    // An unknown length is left out rather than shown as 0:00.
    final details = [
      song.artistLabel,
      if (seconds != null) formatSeconds(seconds),
      difficulty,
    ].where((s) => s.isNotEmpty).join(' · ');

    return Semantics(
      checked: picked,
      label: '${song.title}${song.artistLabel.isEmpty ? '' : ' by ${song.artistLabel}'}',
      excludeSemantics: true,
      onTap: onToggle,
      child: Material(
        color: picked
            ? c.brandPrimary.withValues(alpha: 0.10)
            : c.textPrimary.withValues(alpha: 0.03),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: picked
                ? c.brandPrimary.withValues(alpha: 0.35)
                : c.textPrimary.withValues(alpha: 0.06),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              spacing: 12,
              children: [
                Artwork(imageUrl: song.coverUrl, size: 52, radius: 12, fallbackKey: song.title),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.titleSmall?.copyWith(fontSize: ChummeType.body),
                      ),
                      Text(
                        details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(
                          color: c.textSecondary,
                          fontSize: ChummeType.bodySm,
                        ),
                      ),
                    ],
                  ),
                ),
                _Check(checked: picked),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A square check, filled when picked. The whole row is the tap target.
class _Check extends StatelessWidget {
  const _Check({required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Padding(
      padding: const EdgeInsets.all(10),
      child: AnimatedContainer(
        duration: ChummeMotion.state,
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: checked ? c.brandPrimary : null,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: checked ? c.brandPrimary : c.textPrimary.withValues(alpha: 0.3),
            width: 2,
          ),
        ),
        child: checked ? Icon(PhosphorIconsBold.check, size: 14, color: c.textOnBrand) : null,
      ),
    );
  }
}

/// Says what it does ("Add 2 songs") and hands the picks back.
class _AddFooter extends StatelessWidget {
  const _AddFooter({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.bgCanvas,
        border: Border(top: BorderSide(color: c.hairlineFaint)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ChummeSpace.s4),
        child: SizedBox(
          width: double.infinity,
          child: ChummeButton(
            size: ChummeButtonSize.lg,
            label: switch (count) {
              0 => 'Pick a song',
              1 => 'Add 1 song',
              _ => 'Add $count songs',
            },
            onPressed: count == 0 ? null : onPressed,
          ),
        ),
      ),
    );
  }
}
