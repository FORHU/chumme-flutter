import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/api_exception.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/fixture_format.dart';
import '../data/sport_models.dart';
import '../providers/sports_providers.dart';
import '../widgets/fixture_card.dart';
import '../widgets/fixture_list_skeleton.dart';
import '../widgets/league_filter.dart';

/// The Sports tab: this week's fixtures by day with live matches first, a
/// league filter that's remembered, and search by team, league or stadium.
/// Port of RN `app/(tabs)/sports/index.tsx`.
///
/// Not ported yet: the match room (tapping a team or the fan-room pill), the
/// first-run tutorial, and refetching when the tab regains focus.
class SportsScreen extends ConsumerStatefulWidget {
  const SportsScreen({super.key});

  @override
  ConsumerState<SportsScreen> createState() => _SportsScreenState();
}

class _SportsScreenState extends ConsumerState<SportsScreen> {
  final _scroll = ScrollController();
  String _query = '';

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// "Live Now" is always the first section, so the top is where it is.
  void _jumpToLive() {
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: ChummeMotion.state, curve: Curves.easeOutCubic);
    }
  }

  void _openMatch(SportFixture fixture, {SportTeam? side}) {
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    if (!fixture.isSynced) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Not ready yet. This match is still syncing; try again shortly.'),
        ),
      );
      return;
    }
    // TODO(sports): open the match room on [side] once it's ported.
    messenger.showSnackBar(const SnackBar(content: Text('Match rooms are coming next.')));
  }

  @override
  Widget build(BuildContext context) {
    final fixtures = ref.watch(fixturesProvider);
    final anyLive = fixtures.value?.any((f) => f.isLive) ?? false;

    return Scaffold(
      appBar: ChummeSearchAppBar(
        title: 'Sports',
        searchHint: 'Team, league or stadium',
        tone: ChummeSearchAppBarTone.plain,
        onSearchChanged: (q) => setState(() => _query = q),
        actions: [if (anyLive) _LiveJumpButton(onPressed: _jumpToLive)],
      ),
      body: Column(
        children: [
          LeagueFilter(
            leagues: ref.watch(sportLeaguesProvider).value ?? const [],
            selectedId: ref.watch(selectedLeagueProvider).value,
            onSelect: (id) => ref.read(selectedLeagueProvider.notifier).select(id),
          ),
          Expanded(child: _body(fixtures)),
        ],
      ),
    );
  }

  Widget _body(AsyncValue<List<SportFixture>> fixtures) {
    // A failed background refresh keeps showing the last list.
    final all = fixtures.value;
    if (all == null) {
      final error = fixtures.error;
      if (error == null) return const FixtureListSkeleton();
      return ChummeStateView(
        icon: PhosphorIconsRegular.cloudSlash,
        title: "Couldn't load fixtures",
        subtitle: error is ApiException ? error.message : '$error',
        onRetry: () => ref.invalidate(fixturesProvider),
      );
    }

    final visible = all.where((f) => matchesQuery(f, _query)).toList();
    final sections = fixtureSections(visible);
    final Widget content = sections.isEmpty
        ? _EmptyFixtures(
            query: _query.trim(),
            league: _selectedLeague(),
            onShowAll: () => ref.read(selectedLeagueProvider.notifier).select(null),
          )
        : ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, ChummeSpace.s6),
            children: [
              for (final section in sections) ...[
                _SectionHeader(title: section.title, live: section.isLive),
                for (final fixture in section.fixtures)
                  FixtureCard(
                    key: ValueKey(fixture.id),
                    fixture: fixture,
                    onPressTeam: (f, team) => _openMatch(f, side: team),
                    onPressRoom: _openMatch,
                  ),
              ],
            ],
          );

    return RefreshIndicator(
      onRefresh: () => ref.refresh(fixturesProvider.future),
      // The empty state isn't a list, so it needs to scroll to be pulled.
      child: sections.isEmpty
          ? LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(height: constraints.maxHeight, child: content),
              ),
            )
          : content,
    );
  }

  SportLeague? _selectedLeague() {
    final id = ref.read(selectedLeagueProvider).value;
    final leagues = ref.read(sportLeaguesProvider).value ?? const <SportLeague>[];
    return leagues.where((l) => l.id == id).firstOrNull;
  }
}

class _EmptyFixtures extends StatelessWidget {
  const _EmptyFixtures({required this.query, required this.league, required this.onShowAll});

  final String query;
  final SportLeague? league;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final searching = query.isNotEmpty;
    final inLeague = league == null ? '' : ' in ${league!.name}';
    return ChummeStateView(
      icon: searching ? PhosphorIconsRegular.magnifyingGlass : PhosphorIconsRegular.calendarBlank,
      title: searching ? 'No matches found' : 'No matches scheduled',
      subtitle: searching
          ? 'Nothing matching “$query”$inLeague over the next $fixtureWindowDays days.'
          : league != null
          ? 'Nothing for ${league!.name} in the next $fixtureWindowDays days. Try “All”.'
          : 'Nothing in the next $fixtureWindowDays days. Pull down to refresh.',
      onRetry: searching && league != null ? onShowAll : null,
      actionLabel: 'Search all leagues',
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.live});

  final String title;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: ChummeSpace.s3, bottom: ChummeSpace.s2),
      child: Semantics(
        header: true,
        child: live
            ? Row(
                spacing: 6,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: ChummeColors.live,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Text(
                    title.toUpperCase(),
                    style: t.labelSmall?.copyWith(color: ChummeColors.live, letterSpacing: 0.8),
                  ),
                ],
              )
            : Text(
                title,
                style: t.titleSmall?.copyWith(color: c.textSecondary, fontWeight: FontWeight.w700),
              ),
      ),
    );
  }
}

/// The header's LIVE pill, shown while any match is live: jumps to them.
class _LiveJumpButton extends StatelessWidget {
  const _LiveJumpButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      button: true,
      label: 'Jump to live matches',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onPressed,
        child: const ChummeBadge(label: 'LIVE', tone: ChummeBadgeTone.live),
      ),
    ),
  );
}
