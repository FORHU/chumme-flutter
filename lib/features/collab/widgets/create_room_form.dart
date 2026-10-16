import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';

/// The Room Browser's "Create Room" tab: name the collab, pick public or
/// private, create. Port of RN `CreateRoomForm.tsx` (`CreateRoomFormFields` +
/// `CreateRoomFormButton`) as the browser embeds it, with no song picked yet.
///
/// Not ported: the "Invite link" block. RN fills it with a made-up
/// `chumme://join/crowd/<random>` link (and, for private rooms, a code that
/// isn't the one the room is then created with), so it can't be opened. The
/// real code and link are on the room overview's Share Invite, once the room
/// exists.
class CreateRoomForm extends StatefulWidget {
  const CreateRoomForm({super.key, required this.onCreate});

  /// Called with the trimmed name once the form is valid.
  final void Function(String name, {required bool isPrivate}) onCreate;

  static const maxNameLength = 30;

  @override
  State<CreateRoomForm> createState() => _CreateRoomFormState();
}

class _CreateRoomFormState extends State<CreateRoomForm> {
  final _name = TextEditingController();
  bool? _private;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _trimmed => _name.text.trim();
  bool get _valid => _trimmed.isNotEmpty && _private != null;

  void _create() {
    final messenger = ScaffoldMessenger.of(context);
    if (_trimmed.isEmpty) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Collab Name Required. Enter a collab name to create your room.'),
          ),
        );
      return;
    }
    if (_private == null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Room Type Required. Choose Public or Private to create your room.'),
          ),
        );
      return;
    }
    HapticFeedback.mediumImpact();
    widget.onCreate(_trimmed, isPrivate: _private!);
  }

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: t.labelSmall?.copyWith(color: c.textMuted, fontSize: 10, letterSpacing: 1),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        label('SELECTED SONG'),
        const _SongPlaceholder(),
        const SizedBox(height: ChummeSpace.s6),
        label('COLLAB NAME'),
        TextField(
          controller: _name,
          maxLength: CreateRoomForm.maxNameLength,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Enter collab name...',
            isDense: true,
            // The count is shown below, as RN does.
            counterText: '',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, ChummeSpace.s2, 2, 0),
          child: Row(
            spacing: ChummeSpace.s2,
            children: [
              Expanded(
                child: Text(
                  'This will be visible to other users',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 10),
                ),
              ),
              Text(
                '${_name.text.length}/${CreateRoomForm.maxNameLength}',
                style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 10),
              ),
            ],
          ),
        ),
        const SizedBox(height: ChummeSpace.s6),
        label('COLLAB TYPE'),
        // IntrinsicHeight: the cards stretch to the taller one, and this sits in
        // a scroll view, where the height is otherwise unbounded.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Expanded(
                child: _TypeCard(
                  semanticLabel: 'Public collab',
                  icon: PhosphorIconsBold.globe,
                  title: 'Public Collab',
                  badge: 'OPEN',
                  description: 'Anyone can find and join',
                  selected: _private == false,
                  onTap: () => setState(() => _private = false),
                ),
              ),
              Expanded(
                child: _TypeCard(
                  semanticLabel: 'Private collab',
                  icon: PhosphorIconsBold.lock,
                  title: 'Private Collab',
                  badge: 'CODE REQUIRED',
                  description: 'Only people with code can join',
                  selected: _private == true,
                  onTap: () => setState(() => _private = true),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: ChummeSpace.s6),
        _CreateButton(valid: _valid, onPressed: _create),
      ],
    );
  }
}

/// RN's "Choose song after" card: with no song picked, it says so.
class _SongPlaceholder extends StatelessWidget {
  const _SongPlaceholder();

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final fill = chumme.fills.brandBtn;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ChummePalette.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ChummePalette.white.withValues(alpha: 0.05)),
      ),
      child: Row(
        spacing: 12,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: fill.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(PhosphorIconsFill.globe, size: 20, color: fill),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  'Choose song after',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall?.copyWith(fontSize: 14),
                ),
                Text(
                  "You'll select a song after creating the room",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: fill.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: fill.withValues(alpha: 0.2)),
            ),
            child: Text(
              'MAX 10',
              style: t.labelSmall?.copyWith(color: c.pink500, fontSize: 9, letterSpacing: 0),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeCard extends StatelessWidget {
  const _TypeCard({
    required this.semanticLabel,
    required this.icon,
    required this.title,
    required this.badge,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final String semanticLabel;
  final IconData icon;
  final String title;
  final String badge;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final fill = chumme.fills.brandBtn;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      selected: selected,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected
            ? ChummePalette.pinkLegacyDark.withValues(alpha: 0.15)
            : ChummePalette.white.withValues(alpha: 0.02),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected
                ? fill.withValues(alpha: 0.4)
                : ChummePalette.white.withValues(alpha: 0.05),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: selected ? fill : fill.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 20, color: selected ? c.textPrimary : fill),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: t.titleSmall?.copyWith(fontSize: 14)),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: fill,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            badge,
                            style: t.labelSmall?.copyWith(
                              color: c.textPrimary,
                              fontSize: 9,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          description,
                          style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (selected)
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
                    child: Icon(PhosphorIconsBold.check, size: 12, color: c.textPrimary),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Always tappable: with the form incomplete it says what's missing, as RN
/// does, instead of sitting dead.
class _CreateButton extends StatelessWidget {
  const _CreateButton({required this.valid, required this.onPressed});

  final bool valid;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final muted = c.textPrimary.withValues(alpha: valid ? 1 : 0.4);

    return Semantics(
      button: true,
      label: 'Create collab',
      enabled: valid,
      excludeSemantics: true,
      onTap: onPressed,
      child: Material(
        color: valid ? chumme.fills.brandBtn : ChummePalette.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: ChummeSpace.s2,
              children: [
                Text(
                  valid ? 'Create Collab' : 'Create Collab Room',
                  style: t.labelLarge?.copyWith(
                    fontSize: 14,
                    color: valid ? c.textPrimary : c.textPrimary.withValues(alpha: 0.6),
                  ),
                ),
                Icon(PhosphorIconsBold.arrowRight, size: 16, color: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
