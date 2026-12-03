import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/error_message.dart';
import '../../../ds/chumme_theme.dart';
import '../data/sport_models.dart';
import '../providers/sport_engagement_providers.dart';
import '../providers/sports_providers.dart';
import 'team_crest.dart';

Future<void> showFollowTeamsSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => const _FollowTeamsSheet(),
);

class _FollowTeamsSheet extends ConsumerStatefulWidget {
  const _FollowTeamsSheet();

  @override
  ConsumerState<_FollowTeamsSheet> createState() => _FollowTeamsSheetState();
}

class _FollowTeamsSheetState extends ConsumerState<_FollowTeamsSheet> {
  String? _leagueId;
  String _query = '';
  String? _error;
  final _busy = <String>{};

  Future<void> _follow(SportTeam team, bool follow) async {
    final id = team.id;
    if (id == null || _busy.contains(id)) return;
    setState(() {
      _busy.add(id);
      _error = null;
    });
    try {
      await ref.read(followedTeamsProvider.notifier).setFollowing(team, follow);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final leagues = ref.watch(sportLeaguesProvider).value ?? const <SportLeague>[];
    final selected = leagues.any((league) => league.id == _leagueId)
        ? _leagueId
        : leagues.firstOrNull?.id;
    final follows = ref.watch(followedTeamsProvider);
    final followed = follows.value ?? const <SportTeam>[];
    final teams = selected == null ? null : ref.watch(leagueTeamsProvider(selected));

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.76,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 16),
        child: ListView(
          children: [
            Text('Your teams', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text('Follow clubs to keep their matches together in My teams.'),
            if (followed.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 8,
                  children: [
                    for (final team in followed)
                      InputChip(
                        label: Text(team.abbreviation),
                        onDeleted: _busy.contains(team.id) ? null : () => _follow(team, false),
                      ),
                  ],
                ),
              ),
            if (follows.hasError) ...[
              const Text('Couldn’t load your saved teams.'),
              TextButton(
                onPressed: () => ref.invalidate(followedTeamsProvider),
                child: const Text('Try again'),
              ),
            ],
            const SizedBox(height: 12),
            if (leagues.isNotEmpty)
              DropdownButtonFormField<String>(
                key: ValueKey(selected),
                initialValue: selected,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'League'),
                items: [
                  for (final league in leagues)
                    DropdownMenuItem(
                      value: league.id,
                      child: Text(league.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => setState(() => _leagueId = value),
              ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(labelText: 'Find a team'),
              onChanged: (query) => setState(() => _query = query.trim().toLowerCase()),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: 8),
            selected == null
                ? Center(
                    child: TextButton(
                      onPressed: () => ref.invalidate(sportLeaguesProvider),
                      child: const Text('Reload leagues'),
                    ),
                  )
                : teams?.value == null
                ? Center(
                    child: teams?.hasError == true
                        ? TextButton(
                            onPressed: () => ref.invalidate(leagueTeamsProvider(selected)),
                            child: const Text('Couldn’t load teams. Try again'),
                          )
                        : const CircularProgressIndicator(),
                  )
                : _teamList(teams!.value!, followed),
          ],
        ),
      ),
    );
  }

  Widget _teamList(List<SportTeam> teams, List<SportTeam> followed) {
    final colors = context.chumme.colors;
    final visible = teams
        .where((team) => '${team.displayName} ${team.abbreviation}'.toLowerCase().contains(_query))
        .toList();
    if (visible.isEmpty) return const Center(child: Text('No teams match your search.'));
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final team = visible[index];
        final saved = followed.any((follow) => follow.id == team.id);
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: TeamCrest(team: team, size: 32),
          title: Text(team.displayName),
          trailing: IconButton(
            tooltip: '${saved ? 'Unfollow' : 'Follow'} ${team.displayName}',
            onPressed: team.id == null || _busy.contains(team.id)
                ? null
                : () => _follow(team, !saved),
            icon: _busy.contains(team.id)
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    saved ? Icons.star : Icons.star_border,
                    color: saved ? colors.brandPrimary : colors.textMuted,
                  ),
          ),
        );
      },
    );
  }
}
