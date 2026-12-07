import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/error_message.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../shell/tab_reselect.dart';
import '../data/fixture_format.dart';
import '../data/fixture_cycle.dart';
import '../data/sport_models.dart';
import '../providers/sports_providers.dart';
import '../widgets/day_tabs.dart';
import '../widgets/fixture_card.dart';
import '../widgets/fixture_list_skeleton.dart';
import '../widgets/league_filter.dart';
import '../widgets/follow_teams_sheet.dart';
import '../providers/sport_engagement_providers.dart';

/// The Sports tab: Latest / Today / Upcoming tabs of scoreboard strips
/// (today: live, later, final), a league filter that's remembered, and search
/// by team, league or stadium.
/// Port of RN `app/(tabs)/sports/index.tsx`.
///
/// Tapping a team opens its match room on that side; the fan-room pill opens
/// it to pick one. Not ported yet: the first-run tutorial, and refetching
/// when the tab regains focus.
class SportsScreen extends ConsumerStatefulWidget {
  const SportsScreen({super.key});

  @override
  ConsumerState<SportsScreen> createState() => _SportsScreenState();
}

class _SportsScreenState extends ConsumerState<SportsScreen> {
  final _scroll = ScrollController();
  final _search = GlobalKey<ChummeSearchAppBarState>();
  String _query = '';
  FixtureDay _day = FixtureDay.recent;

  /// Sections folded shut, by title; reset when the tab changes.
  final _collapsed = <String>{};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// "Live Now" is always the first section, so the top is where it is.
  void _jumpToLive() {
    if (_day != FixtureDay.today) return _selectDay(FixtureDay.today);
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: ChummeMotion.state, curve: Curves.easeOutCubic);
    }
  }

  void _selectDay(FixtureDay day) {
    if (day == _day) return;
    setState(() {
      _day = day;
      _collapsed.clear();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _toggleSection(String title) => setState(() {
    if (!_collapsed.remove(title)) _collapsed.add(title);
  });

  void _openMatch(SportFixture fixture, {SportTeam? side}) {
    final messenger = ScaffoldMessenger.of(context);
    if (!fixture.isSynced) {
      messenger.toast('Not ready yet. This match is still syncing; try again shortly.');
      return;
    }
    context.push(Routes.matchRoomLocation(fixture.id, sideTeamId: side?.id), extra: fixture);
  }

  @override
  Widget build(BuildContext context) {
    final fixtures = ref.watch(fixturesProvider);
    final anyLive = fixtures.value?.any((f) => f.isLive) ?? false;

    return Scaffold(
      appBar: ChummeSearchAppBar(
        key: _search,
        title: 'Sports',
        searchHint: 'Team, league or stadium',
        tone: ChummeSearchAppBarTone.plain,
        onSearchChanged: (q) => setState(() => _query = q),
        actions: [
          if (anyLive) _LiveJumpButton(onPressed: _jumpToLive),
          LeagueFilterButton(
            leagues: ref.watch(sportLeaguesProvider).value ?? const [],
            selectedId: ref.watch(selectedLeagueProvider).value,
            onSelect: (id) => ref.read(selectedLeagueProvider.notifier).select(id),
          ),
        ],
      ),
      body: Column(
        children: [
          DayTabs(selected: _day, onSelect: _selectDay, anyLive: anyLive),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      ChoiceChip(
                        label: const Text('All matches'),
                        selected: !ref.watch(followedMatchesOnlyProvider),
                        onSelected: (_) =>
                            ref.read(followedMatchesOnlyProvider.notifier).select(false),
                      ),
                      ChoiceChip(
                        label: const Text('My teams'),
                        selected: ref.watch(followedMatchesOnlyProvider),
                        onSelected: (_) =>
                            ref.read(followedMatchesOnlyProvider.notifier).select(true),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Follow teams',
                  onPressed: () => showFollowTeamsSheet(context),
                  icon: const Icon(Icons.star_border),
                ),
              ],
            ),
          ),
          Expanded(child: _body(fixtures)),
        ],
      ),
    );
  }

  Widget _body(AsyncValue<List<SportFixture>> fixtures) {
    final followedOnly = ref.watch(followedMatchesOnlyProvider);
    final follows = followedOnly ? ref.watch(followedTeamsProvider) : null;
    if (followedOnly && follows?.hasValue != true) {
      if (follows?.hasError == true) {
        return ChummeStateView(
          icon: PhosphorIconsRegular.cloudSlash,
          title: 'Couldn’t load your teams',
          subtitle: 'Try again to see your saved teams and their matches.',
          onRetry: () => ref.invalidate(followedTeamsProvider),
        );
      }
      return const FixtureListSkeleton();
    }
    if (followedOnly && follows?.hasValue == true && follows!.value!.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Follow your teams'),
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Their matches will appear here.'),
            ),
            FilledButton(
              onPressed: () => showFollowTeamsSheet(context),
              child: const Text('Choose teams'),
            ),
          ],
        ),
      );
    }
    // A failed background refresh keeps showing the last list.
    final all = fixtures.value;
    if (all == null) {
      final error = fixtures.error;
      if (error == null) return const FixtureListSkeleton();
      return ChummeStateView(
        icon: PhosphorIconsRegular.cloudSlash,
        title: "Couldn't load fixtures",
        subtitle: errorMessage(error),
        onRetry: () => ref.invalidate(fixturesProvider),
      );
    }

    // Apply the cycle before search so hiding the new game cannot revive old
    // results. Recheck cached results when a background request fails, too.
    final followedIds =
        follows?.value?.map((team) => team.id).whereType<String>().toSet() ?? const <String>{};
    final visible = cycleFixtures(all)
        .where(
          (f) =>
              matchesQuery(f, _query) &&
              (!followedOnly ||
                  followedIds.contains(f.homeTeam.id) ||
                  followedIds.contains(f.awayTeam.id)),
        )
        .toList();
    final sections = daySections(_day, visible);
    final Widget content = sections.isEmpty
        ? _EmptyFixtures(
            day: _day,
            query: _query.trim(),
            league: _selectedLeague(),
            onShowAll: () => ref.read(selectedLeagueProvider.notifier).select(null),
            onClearSearch: () => _search.currentState?.clear(),
          )
        : ScrollToTopOnReselect(
            tab: Routes.sports,
            controller: _scroll,
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, ChummeSpace.s6),
              children: [
                for (final section in sections) ...[
                  _SectionHeader(
                    title: section.title,
                    live: section.isLive,
                    count: section.fixtures.length,
                    collapsed: _collapsed.contains(section.title),
                    onToggle: section.isLive ? null : () => _toggleSection(section.title),
                  ),
                  if (!_collapsed.contains(section.title))
                    for (final fixture in section.fixtures)
                      FixtureCard(
                        key: ValueKey(fixture.id),
                        fixture: fixture,
                        onPressTeam: (f, team) => _openMatch(f, side: team),
                        onPressRoom: _openMatch,
                      ),
                ],
              ],
            ),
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
  const _EmptyFixtures({
    required this.day,
    required this.query,
    required this.league,
    required this.onShowAll,
    required this.onClearSearch,
  });

  final FixtureDay day;
  final String query;
  final SportLeague? league;
  final VoidCallback onShowAll;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    final searching = query.isNotEmpty;
    final inLeague = league == null ? '' : ' in ${league!.name}';
    final when = switch (day) {
      FixtureDay.recent => 'in the past 7 days',
      FixtureDay.today => 'today',
      FixtureDay.upcoming => 'over the next $fixtureWindowDays days',
    };
    if (searching) {
      return ChummeNoResults(
        query: query,
        onClear: onClearSearch,
        subtitle: 'No match$inLeague $when.',
        action: league == null
            ? null
            : Column(
                children: [
                  FilledButton(onPressed: onClearSearch, child: const Text('Clear search')),
                  TextButton(onPressed: onShowAll, child: const Text('Search all leagues')),
                ],
              ),
      );
    }
    return ChummeStateView(
      icon: PhosphorIconsRegular.calendarBlank,
      title: day == FixtureDay.recent ? 'No recent results' : 'No matches scheduled',
      subtitle: league != null
          ? 'Nothing for ${league!.name} $when. Try “All leagues” in the filter.'
          : 'Nothing $when. Pull down to refresh.',
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.live,
    required this.count,
    required this.collapsed,
    this.onToggle,
  });

  final String title;
  final bool live;
  final int count;
  final bool collapsed;

  /// Folds the section; null for "Live Now", which always shows.
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final color = live ? ChummeColors.live : c.textSecondary;
    final rule = (live ? ChummeColors.live : c.textPrimary).withValues(alpha: live ? 0.28 : 0.08);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, ChummeSpace.s3, 0, ChummeSpace.s1),
      child: Row(
        spacing: 8,
        children: [
          if (live)
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(color: ChummeColors.live, shape: BoxShape.circle),
            ),
          Semantics(
            header: true,
            child: Text(
              title.toUpperCase(),
              style: t.labelSmall?.copyWith(
                color: color,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: color.withValues(alpha: live ? 0.16 : 0.10),
              borderRadius: BorderRadius.circular(ChummeRadius.pill),
            ),
            child: Text(
              '$count',
              style: t.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w700),
            ),
          ),
          // A hairline carries the eye from the title across to the fold control.
          Expanded(child: Container(height: 1, color: rule)),
          if (onToggle != null)
            Semantics(
              button: true,
              label: '${collapsed ? 'Show' : 'Hide'} $title',
              excludeSemantics: true,
              child: InkWell(
                onTap: onToggle,
                customBorder: const CircleBorder(),
                child: SizedBox.square(
                  dimension: 40,
                  child: Center(
                    child: AnimatedRotation(
                      turns: collapsed ? 0.5 : 0,
                      duration: reduceMotion ? Duration.zero : ChummeMotion.state,
                      curve: ChummeMotion.stateCurve,
                      child: Icon(PhosphorIconsBold.caretUp, size: 14, color: c.textMuted),
                    ),
                  ),
                ),
              ),
            )
          else
            const SizedBox(width: 12, height: 40),
        ],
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
