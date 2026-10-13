import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/auth/auth_session.dart';

/// Stand-in for a tab until its feature lands. Delete once every tab is real.
class PlaceholderTab extends ConsumerWidget {
  const PlaceholderTab({super.key, required this.title, required this.when});

  final String title;

  /// When this screen gets built, e.g. "Day 9" or "Sprint 2" (see the plan).
  final String when;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Text('Coming: $when', style: Theme.of(context).textTheme.titleMedium),
            if (user != null) Text('Signed in as @${user.username}'),
            if (kDebugMode)
              OutlinedButton(
                onPressed: () => context.push(Routes.apiCheck),
                child: const Text('API check'),
              ),
            if (kDebugMode)
              OutlinedButton(
                onPressed: () => context.push(Routes.designSystem),
                child: const Text('Design system'),
              ),
            TextButton(
              onPressed: () => ref.read(authSessionProvider.notifier).signOut(),
              child: const Text('Sign out'),
            ),
          ],
        ),
      ),
    );
  }
}
