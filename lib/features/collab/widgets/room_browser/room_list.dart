import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../core/api/api_exception.dart';
import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/music_models.dart';
import '../../data/studio_repository.dart';
import '../../providers/library_providers.dart';
import '../../providers/studio_providers.dart';
import '../room_section_label.dart';
import 'room_row.dart';

/// The "Rooms" tab. Only rooms whose host has picked a song are listed: one
/// without is still being set up (or was abandoned), and joining it ends on a
/// "Room Not Active" dead end. Hosts still see their own, to resume or delete.
///
/// Each room's song comes from the song list, by id; one not in it (the list
/// is capped) just goes without its song line.
class RoomList extends ConsumerWidget {
  const RoomList({
    super.key,
    required this.currentUserId,
    required this.deletingId,
    required this.onRefresh,
    required this.onOpen,
    required this.onMore,
    required this.onStart,
  });

  final String? currentUserId;
  final String? deletingId;
  final Future<void> Function() onRefresh;
  final Future<void> Function(Studio studio, {required bool isOwner, Track? song}) onOpen;
  final void Function(Studio studio, Track? song) onMore;
  final VoidCallback onStart;

  bool _visible(Studio s) =>
      !s.deleted && (s.hasSong || (currentUserId != null && s.ownerId == currentUserId));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final studios = ref.watch(studiosProvider);
    final songs = {for (final s in ref.watch(songListProvider).value ?? const <Track>[]) s.id: s};

    /// Something scrollable for the pull to refresh to grab.
    Widget message(Widget child) => ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: ChummeSpace.s4),
      children: [child],
    );

    return RefreshIndicator(
      color: c.brandPrimary,
      onRefresh: onRefresh,
      child: studios.when(
        skipLoadingOnReload: true,
        // Starts below where the "LIVE NOW" label will sit.
        loading: () => const ChummeListSkeleton(
          label: 'Loading rooms',
          count: 5,
          leadingSize: 56,
          leadingRadius: 12,
          card: true,
          spacing: ChummeSpace.s2,
          padding: EdgeInsets.fromLTRB(ChummeSpace.s4, ChummeSpace.s6, ChummeSpace.s4, 0),
        ),
        error: (e, _) => message(
          SizedBox(
            height: 320,
            child: ChummeStateView(
              icon: PhosphorIconsFill.warningCircle,
              title: 'Something went wrong',
              subtitle: e is ApiException ? e.message : 'Failed to load rooms. Please try again.',
              onRetry: () => ref.invalidate(studiosProvider),
            ),
          ),
        ),
        data: (all) {
          final shown = all.where(_visible).toList();
          if (shown.isEmpty) return _EmptyRooms(onStart: onStart, onRefresh: onRefresh);
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(ChummeSpace.s4, 0, ChummeSpace.s4, ChummeSpace.s7),
            itemCount: shown.length + 1,
            separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 0 : ChummeSpace.s2),
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
                  child: Row(
                    children: [
                      Expanded(child: RoomSectionLabel('LIVE NOW · ${shown.length}')),
                      Text(
                        'Pull to refresh',
                        style: t.bodySmall?.copyWith(
                          color: c.textMuted,
                          fontSize: ChummeType.bodySm,
                        ),
                      ),
                    ],
                  ),
                );
              }
              final studio = shown[i - 1];
              final isOwner = currentUserId != null && studio.ownerId == currentUserId;
              final song = studio.hasSong ? songs[studio.activeSongId] : null;
              return _Entrance(
                key: ValueKey(studio.id),
                index: i - 1,
                child: RoomRow(
                  studio: studio,
                  song: song,
                  isOwner: isOwner,
                  deleting: deletingId == studio.id,
                  onTap: () => onOpen(studio, isOwner: isOwner, song: song),
                  onMore: () => onMore(studio, song),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// No rooms live: a real way forward, straight to the Start a room tab.
class _EmptyRooms extends StatelessWidget {
  const _EmptyRooms({required this.onStart, required this.onRefresh});

  final VoidCallback onStart;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return LayoutBuilder(
      // Fills the tab, so it centres, and still scrolls for pull to refresh.
      builder: (context, box) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, ChummeSpace.s6, 32, 96),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: c.brandPrimary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(PhosphorIconsRegular.microphone, size: 40, color: c.brandPrimary),
                ),
                const SizedBox(height: ChummeSpace.s4),
                Text(
                  'No rooms live right now',
                  textAlign: TextAlign.center,
                  style: t.titleMedium?.copyWith(fontSize: ChummeType.title),
                ),
                const SizedBox(height: ChummeSpace.s4),
                Text(
                  'Start one, pick a song and invite your friends. It takes a few seconds.',
                  textAlign: TextAlign.center,
                  style: t.bodyMedium?.copyWith(
                    color: c.textSecondary,
                    fontSize: ChummeType.body,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: ChummeSpace.s6),
                ChummeButton(size: ChummeButtonSize.lg, label: 'Start a room', onPressed: onStart),
                const SizedBox(height: ChummeSpace.s2),
                TextButton(
                  onPressed: onRefresh,
                  style: TextButton.styleFrom(
                    foregroundColor: c.brandPrimary,
                    minimumSize: const Size(44, 44),
                  ),
                  child: const Text('Refresh'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades a row up into place, the first few staggered. RN `FadeInDown` with a
/// delay of `200 + min(index, 5) * 100` ms; later rows (mounted while
/// scrolling) all enter together, so they don't lag.
class _Entrance extends StatefulWidget {
  const _Entrance({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  static const _maxStaggered = 5;

  @override
  State<_Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<_Entrance> with SingleTickerProviderStateMixin {
  static const _slide = Duration(milliseconds: 450);

  late final int _delayMs = 200 + math.min(widget.index, _Entrance._maxStaggered) * 100;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _delayMs) + _slide,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Interval(_delayMs / (_delayMs + _slide.inMilliseconds), 1, curve: Curves.easeOutCubic),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    MediaQuery.disableAnimationsOf(context) ? _controller.value = 1 : _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curve,
    child: widget.child,
    builder: (context, child) => Opacity(
      opacity: _curve.value,
      child: Transform.translate(offset: Offset(0, -20 * (1 - _curve.value)), child: child),
    ),
  );
}
