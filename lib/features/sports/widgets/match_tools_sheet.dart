import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/error_message.dart';
import '../../../core/push/push_notifications.dart';
import '../data/sport_engagement.dart';
import '../data/sport_models.dart';
import '../data/sports_repository.dart';
import '../providers/sport_engagement_providers.dart';

class _MatchToolsNotice implements Exception {
  const _MatchToolsNotice(this.message);
  final String message;
}

Future<void> showMatchToolsSheet(BuildContext context, SportFixture fixture) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _MatchToolsSheet(fixture: fixture),
    );

class _MatchToolsSheet extends ConsumerStatefulWidget {
  const _MatchToolsSheet({required this.fixture});
  final SportFixture fixture;

  @override
  ConsumerState<_MatchToolsSheet> createState() => _MatchToolsSheetState();
}

class _MatchToolsSheetState extends ConsumerState<_MatchToolsSheet> {
  bool _busy = false;
  String? _error;
  int _minutes = 10;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      ref.invalidate(matchEngagementProvider(widget.fixture.id));
      await ref.read(matchEngagementProvider(widget.fixture.id).future);
    } catch (error) {
      if (mounted) {
        setState(() => _error = error is _MatchToolsNotice ? error.message : errorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remind() => _run(() async {
    if (!await ref.read(pushNotificationsProvider).prepareForReminder()) {
      throw const _MatchToolsNotice(
        'Enable push notifications for Chumme in Settings, then try again.',
      );
    }
    await ref.read(sportsRepositoryProvider).remind(widget.fixture.id, _minutes);
  });

  @override
  Widget build(BuildContext context) {
    final fixture = widget.fixture;
    final state = ref.watch(matchEngagementProvider(fixture.id));
    final summary = state.value;
    final followed = ref.watch(followedTeamsProvider);
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          Text(
            '${fixture.homeTeam.abbreviation} vs ${fixture.awayTeam.abbreviation}',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(matchVoicePrompt(fixture)),
          const SizedBox(height: 20),
          Text('Keep up with your teams', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (followed.hasError)
            TextButton(
              onPressed: () => ref.invalidate(followedTeamsProvider),
              child: const Text('Reload saved teams'),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final team in [fixture.homeTeam, fixture.awayTeam])
                  FilterChip(
                    label: Text(team.abbreviation),
                    avatar: const Icon(Icons.star_border, size: 18),
                    selected: followed.value?.any((saved) => saved.id == team.id) ?? false,
                    onSelected: _busy || followed.isLoading || team.id == null
                        ? null
                        : (follow) => _run(
                            () =>
                                ref.read(followedTeamsProvider.notifier).setFollowing(team, follow),
                          ),
                  ),
              ],
            ),
          const Divider(height: 32),
          if (summary == null)
            if (state.hasError)
              TextButton(
                onPressed: () => ref.invalidate(matchEngagementProvider(fixture.id)),
                child: const Text('Couldn’t load match tools. Try again'),
              )
            else
              const Center(child: CircularProgressIndicator())
          else ...[
            Text('Fan prediction', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              summary.predictionsOpen
                  ? 'Who wins? You can change your pick until kickoff.'
                  : 'Predictions are closed. Share your reaction in the match room.',
            ),
            const SizedBox(height: 8),
            _predictions(summary),
            const SizedBox(height: 8),
            Text('${summary.totalVotes} ${summary.totalVotes == 1 ? 'prediction' : 'predictions'}'),
            const Divider(height: 32),
            Text('Kickoff reminder', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            if (summary.reminderStatus == 'sent')
              const Text('Your kickoff reminder was sent.')
            else if (summary.reminderMinutes != null &&
                ['pending', 'waiting'].contains(summary.reminderStatus)) ...[
              Text(
                summary.reminderStatus == 'waiting'
                    ? 'Your reminder is saved. We’re waiting for a confirmed kickoff time.'
                    : 'Saved for ${summary.reminderMinutes} minutes before kickoff. We follow updated kickoff times.',
              ),
              TextButton.icon(
                onPressed: _busy
                    ? null
                    : () =>
                          _run(() => ref.read(sportsRepositoryProvider).cancelReminder(fixture.id)),
                icon: const Icon(Icons.notifications_off_outlined),
                label: const Text('Cancel reminder'),
              ),
            ] else if (fixture.status == SportEventStatus.scheduled &&
                fixture.gameDate.isAfter(DateTime.now())) ...[
              if (summary.reminderStatus == 'failed')
                const Text(
                  'We couldn’t deliver the last reminder. Check notification settings before trying again.',
                ),
              if (!summary.remindersAvailable)
                const Text('Kickoff notifications are temporarily unavailable.')
              else ...[
                Wrap(
                  spacing: 8,
                  children: [
                    for (final minutes in [5, 10, 30])
                      ChoiceChip(
                        label: Text('$minutes min'),
                        selected: _minutes == minutes,
                        onSelected: _busy ? null : (_) => setState(() => _minutes = minutes),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _busy ? null : _remind,
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('Remind me'),
                ),
              ],
            ] else
              const Text('Reminders are available when a future kickoff is scheduled.'),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          if (_busy)
            const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
        ],
      ),
    );
  }

  Widget _predictions(SportEngagement summary) {
    final fixture = widget.fixture;
    final open =
        summary.predictionsOpen &&
        fixture.status == SportEventStatus.scheduled &&
        fixture.gameDate.isAfter(DateTime.now());
    final choices = {
      'HOME': fixture.homeTeam.abbreviation,
      if (summary.drawAllowed) 'DRAW': 'Draw',
      'AWAY': fixture.awayTeam.abbreviation,
    };
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final choice in choices.entries)
          ChoiceChip(
            label: Text('${choice.value} · ${summary.votes[choice.key] ?? 0}'),
            selected: summary.myPrediction == choice.key,
            onSelected: !open || _busy
                ? null
                : (_) => _run(() async {
                    await ref.read(sportsRepositoryProvider).predict(fixture.id, choice.key);
                  }),
          ),
      ],
    );
  }
}
