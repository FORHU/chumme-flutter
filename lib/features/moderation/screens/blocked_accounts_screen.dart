import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/moderation_models.dart';
import '../providers/blocked_users_provider.dart';
import '../widgets/block_prompts.dart';

/// Everyone you've blocked, with Unblock. Port of RN
/// `app/blocked-accounts.tsx`, reached from the Profile tab (RN goes through
/// Settings › Privacy, which isn't ported yet).
///
/// Added over RN: real profile photos instead of initials only, and tapping a
/// row opens that person's profile.
class BlockedAccountsScreen extends ConsumerStatefulWidget {
  const BlockedAccountsScreen({super.key});

  @override
  ConsumerState<BlockedAccountsScreen> createState() => _BlockedAccountsScreenState();
}

class _BlockedAccountsScreenState extends ConsumerState<BlockedAccountsScreen> {
  @override
  void initState() {
    super.initState();
    // Fetched fresh each time the screen opens, as RN. The first watch below
    // already does that when nothing is cached.
    if (ref.read(blockedUsersProvider).hasValue) Future.microtask(_refresh);
  }

  Future<void> _refresh() async {
    await ref.read(blockedUsersProvider.notifier).refresh();
    if (!mounted) return;
    final state = ref.read(blockedUsersProvider);
    // A failure with a list on screen keeps the list and says so.
    if (state.hasError && state.hasValue) {
      final e = state.error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Couldn’t refresh blocked accounts. ${e is ApiException ? e.message : ''}'.trim(),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocked = ref.watch(blockedUsersProvider);
    final list = blocked.value;

    final Widget body;
    if (list != null && list.isNotEmpty) {
      body = _BlockedList(accounts: list, onRefresh: _refresh);
    } else if (blocked.isLoading) {
      body = const ChummeListSkeleton(
        label: 'Loading blocked accounts',
        count: 5,
        leadingSize: 44,
        leadingRadius: 22,
        padding: EdgeInsets.symmetric(horizontal: ChummeSpace.s6, vertical: ChummeSpace.s3),
      );
    } else if (blocked.hasError && list == null) {
      body = ChummeStateView(
        icon: PhosphorIconsRegular.cloudSlash,
        title: 'Couldn’t load blocked accounts',
        subtitle: 'Check your connection and try again.',
        onRetry: () => ref.invalidate(blockedUsersProvider),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _refresh,
        child: const CustomScrollView(
          physics: AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: ChummeStateView(
                icon: PhosphorIconsRegular.shieldCheck,
                title: 'No blocked accounts',
                subtitle: 'People you block won’t be able to find your profile or message you.',
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Blocked accounts')),
      body: body,
    );
  }
}

class _BlockedList extends StatelessWidget {
  const _BlockedList({required this.accounts, required this.onRefresh});

  final List<BlockedUser> accounts;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final n = accounts.length;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: ChummeSpace.s7),
        itemCount: n + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(
                ChummeSpace.s6,
                ChummeSpace.s3,
                ChummeSpace.s6,
                ChummeSpace.s2,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: ChummeSpace.s1,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      '$n BLOCKED ACCOUNT${n == 1 ? '' : 'S'}',
                      style: t.labelSmall?.copyWith(color: c.textMuted, letterSpacing: 1),
                    ),
                  ),
                  Text(
                    'They can’t find your profile or message you, and you won’t see their posts.',
                    style: t.bodySmall?.copyWith(color: c.textMuted),
                  ),
                ],
              ),
            );
          }
          final account = accounts[i - 1];
          return _BlockedRow(key: ValueKey(account.id), account: account);
        },
      ),
    );
  }
}

class _BlockedRow extends ConsumerWidget {
  const _BlockedRow({super.key, required this.account});

  final BlockedUser account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final pending = ref.watch(blockPendingProvider.select((ids) => ids.contains(account.id)));
    final handle = handleOf(account.username);

    return InkWell(
      onTap: () => context.push(Routes.userLocation(account.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s6, vertical: ChummeSpace.s3),
        child: Row(
          spacing: 14,
          children: [
            ChummeAvatar(
              src: account.avatarUrl,
              initials: ChummeAvatar.initialsOf(account.displayName),
              size: 44,
            ),
            Expanded(
              child: Semantics(
                button: true,
                hint: 'Opens their profile',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 1,
                  children: [
                    Text(
                      account.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall?.copyWith(color: c.textPrimary),
                    ),
                    if (handle.isNotEmpty && handle != '@${account.displayName}')
                      Text(
                        handle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(color: c.textMuted),
                      ),
                  ],
                ),
              ),
            ),
            ChummeButton(
              label: 'Unblock',
              variant: ChummeButtonVariant.secondary,
              size: ChummeButtonSize.sm,
              loading: pending,
              semanticLabel: 'Unblock ${account.displayName}',
              onPressed: () => confirmUnblock(context, ref, account.target),
            ),
          ],
        ),
      ),
    );
  }
}
