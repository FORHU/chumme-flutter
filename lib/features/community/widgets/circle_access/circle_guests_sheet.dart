import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../core/api/error_message.dart';
import '../../../../ds/chumme_theme.dart';
import '../../../../ds/sheets.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/circle_access.dart';
import '../../data/room_category.dart';
import '../../providers/circle_actions.dart';
import '../../providers/circles_providers.dart';

/// The owner's list of who else may see and enter their personal Circle:
/// add someone by username, remove anyone already in.
Future<void> showCircleGuests(BuildContext context, RoomCategory circle) => showChummeSheet<void>(
  context,
  maxHeightFactor: 0.8,
  builder: (_) => _GuestsSheet(circle: circle),
);

class _GuestsSheet extends ConsumerStatefulWidget {
  const _GuestsSheet({required this.circle});

  final RoomCategory circle;

  @override
  ConsumerState<_GuestsSheet> createState() => _GuestsSheetState();
}

class _GuestsSheetState extends ConsumerState<_GuestsSheet> {
  final _username = TextEditingController();
  String? _error;
  bool _adding = false;

  /// Guests being removed, so their button can't fire twice.
  final _removing = <String>{};

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    // People type the handle as they see it, with its @.
    final username = _username.text.trim().replaceFirst(RegExp('^@'), '');
    if (username.isEmpty || _adding) return;
    setState(() {
      _adding = true;
      _error = null;
    });
    String? error;
    try {
      await ref.read(circleActionsProvider).grantAccess(widget.circle.id, username);
    } catch (e) {
      error = errorMessage(e, fallback: 'Couldn’t add @$username. Please try again.');
    }
    if (!mounted) return;
    setState(() {
      _adding = false;
      _error = error;
      if (error == null) _username.clear();
    });
  }

  Future<void> _remove(CircleGuest guest) async {
    if (!_removing.add(guest.id)) return;
    setState(() {});
    await runCircleAction(
      context,
      () => ref.read(circleActionsProvider).revokeAccess(widget.circle.id, guest.id),
      failedTitle: 'Couldn’t remove',
      fallbackMessage: 'Please try again.',
    );
    if (mounted) setState(() => _removing.remove(guest.id));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final guests = ref.watch(circleGuestsProvider(widget.circle.id));

    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Who can access',
              style: t.titleMedium?.copyWith(fontSize: ChummeType.title),
            ),
          ),
          const SizedBox(height: ChummeSpace.s1),
          Text(
            '“${widget.circle.name}” is personal: only you and the people here can see it.',
            style: t.bodyMedium?.copyWith(color: c.textSecondary, height: 1.5),
          ),
          const SizedBox(height: ChummeSpace.s4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: ChummeSpace.s2,
            children: [
              Expanded(
                child: TextField(
                  controller: _username,
                  enabled: !_adding,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() => _error = null),
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(
                    hintText: 'Username',
                    prefixText: '@',
                    errorText: _error,
                    errorMaxLines: 3,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: ChummeButton(
                  label: 'Add',
                  loading: _adding,
                  onPressed: _username.text.trim().isEmpty || _adding ? null : _add,
                ),
              ),
            ],
          ),
          const SizedBox(height: ChummeSpace.s4),
          Flexible(
            child: switch (guests) {
              AsyncValue(:final value?) when value.isEmpty => Padding(
                padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s6),
                child: Text(
                  'No one else yet.',
                  textAlign: TextAlign.center,
                  style: t.bodyMedium?.copyWith(color: c.textMuted),
                ),
              ),
              AsyncValue(:final value?) => ListView.separated(
                shrinkWrap: true,
                itemCount: value.length,
                separatorBuilder: (_, _) => const SizedBox(height: ChummeSpace.s2),
                itemBuilder: (context, i) => _GuestRow(
                  guest: value[i],
                  removing: _removing.contains(value[i].id),
                  onRemove: () => _remove(value[i]),
                ),
              ),
              AsyncValue(:final error?) => Padding(
                padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      errorMessage(error, fallback: 'Couldn’t load who has access.'),
                      textAlign: TextAlign.center,
                      style: t.bodyMedium?.copyWith(color: c.textMuted),
                    ),
                    TextButton(
                      onPressed: () => ref.invalidate(circleGuestsProvider(widget.circle.id)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              _ => const Padding(
                padding: EdgeInsets.symmetric(vertical: ChummeSpace.s6),
                child: Center(child: CircularProgressIndicator()),
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _GuestRow extends StatelessWidget {
  const _GuestRow({required this.guest, required this.removing, required this.onRemove});

  final CircleGuest guest;
  final bool removing;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final name = guest.name?.trim();
    return Row(
      spacing: ChummeSpace.s3,
      children: [
        ChummeAvatar(src: guest.avatarUrl, name: name ?? guest.username),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name == null || name.isEmpty ? '@${guest.username}' : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.titleSmall,
              ),
              if (name != null && name.isNotEmpty)
                Text(
                  '@${guest.username}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: c.textMuted),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Remove @${guest.username}',
          onPressed: removing ? null : onRemove,
          icon: const Icon(PhosphorIconsRegular.userMinus),
        ),
      ],
    );
  }
}
