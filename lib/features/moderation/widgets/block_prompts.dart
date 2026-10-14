import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../data/moderation_models.dart';
import '../providers/blocked_users_provider.dart';

/// Block / unblock one person, with the confirmation and feedback every entry
/// point shares (profile menu, report confirmation, blocked list). RN
/// `modules/moderation/useBlockUser.ts`.
///
/// Returns whether the change went through.
Future<bool> confirmBlock(BuildContext context, WidgetRef ref, ModerationTarget target) async {
  final ok = await _confirm(
    context,
    title: 'Block ${target.label}?',
    message:
        'They won’t be able to find your profile, see your posts or message you. '
        'We won’t tell them you blocked them.',
    confirmLabel: 'Block',
    destructive: true,
  );
  if (!ok || !context.mounted) return false;
  return _run(
    context,
    () => ref.read(blockedUsersProvider.notifier).block(target),
    done: '${target.label} blocked',
    failed: 'Couldn’t block ${target.label}',
  );
}

Future<bool> confirmUnblock(BuildContext context, WidgetRef ref, ModerationTarget target) async {
  final ok = await _confirm(
    context,
    title: 'Unblock ${target.label}?',
    message:
        'They’ll be able to see your profile and message you again, '
        'depending on your privacy settings.',
    confirmLabel: 'Unblock',
  );
  if (!ok || !context.mounted) return false;
  return _run(
    context,
    () => ref.read(blockedUsersProvider.notifier).unblock(target.id),
    done: '${target.label} unblocked',
    failed: 'Couldn’t unblock ${target.label}',
  );
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(
          style: destructive
              ? TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error)
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<bool> _run(
  BuildContext context,
  Future<void> Function() action, {
  required String done,
  required String failed,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await action();
    messenger?.showSnackBar(SnackBar(content: Text(done)));
    return true;
  } on ApiException catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text('$failed. ${e.message}')));
    return false;
  }
}
