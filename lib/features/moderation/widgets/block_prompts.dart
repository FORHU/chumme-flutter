import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../ds/dialogs.dart';
import '../../../ds/toast.dart';
import '../data/moderation_models.dart';
import '../providers/blocked_users_provider.dart';

/// Block / unblock one person, with the confirmation and feedback every entry
/// point shares (profile menu, report confirmation, blocked list). RN
/// `modules/moderation/useBlockUser.ts`.
///
/// Returns whether the change went through.
Future<bool> confirmBlock(BuildContext context, WidgetRef ref, ModerationTarget target) async {
  final ok = await showChummeConfirm(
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
  final ok = await showChummeConfirm(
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

Future<bool> _run(
  BuildContext context,
  Future<void> Function() action, {
  required String done,
  required String failed,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await action();
    messenger?.toast(done);
    return true;
  } on ApiException catch (e) {
    messenger?.toast('$failed. ${errorMessage(e)}');
    return false;
  }
}
