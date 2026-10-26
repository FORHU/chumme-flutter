import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../data/circle_drafts.dart';
import '../../providers/circle_actions.dart';
import 'form_sheet.dart';
import 'pickers.dart';

/// Start a room in a Circle: name, colour theme, optional description, and a
/// live preview. Port of RN `CreateSubcategoryModal`.
Future<void> showCreateRoomSheet(BuildContext context, {required String circleId}) =>
    showFormSheet<void>(context, (_) => _CreateRoomForm(circleId: circleId));

class _CreateRoomForm extends ConsumerStatefulWidget {
  const _CreateRoomForm({required this.circleId});

  final String circleId;

  @override
  ConsumerState<_CreateRoomForm> createState() => _CreateRoomFormState();
}

class _CreateRoomFormState extends ConsumerState<_CreateRoomForm> {
  static const _nameMax = 30;

  final _name = TextEditingController();
  final _note = TextEditingController();
  ColorTheme _theme = colorThemes.firstWhere((t) => t.id == defaultColorTheme);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final ownerId = ref.read(currentUserProvider)?.id;
    if (ownerId == null) return;
    setState(() => _busy = true);
    final created = await runCircleAction(
      context,
      () => ref
          .read(circleActionsProvider)
          .createRoom(
            NewRoom(
              name: _name.text.trim(),
              circleId: widget.circleId,
              ownerId: ownerId,
              theme: _theme,
              note: _note.text.trim().isEmpty ? null : _note.text.trim(),
            ),
          ),
      failedTitle: 'Couldn’t create',
      fallbackMessage: 'Failed to create subcategory. Please try again.',
    );
    if (!mounted) return;
    if (created) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final name = _name.text.trim();
    return FormSheetScaffold(
      title: 'Create Subcategory',
      submitLabel: 'Create Subcategory',
      busy: _busy,
      onSubmit: name.isEmpty ? null : _submit,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormLabel('Name', trailing: '${_name.text.length}/$_nameMax'),
            TextField(
              controller: _name,
              maxLength: _nameMax,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'e.g. Chika & Chill', counterText: ''),
            ),
          ],
        ),
        ColorThemePicker(selected: _theme, onSelect: (t) => setState(() => _theme = t)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FormLabel('Description (optional)'),
            TextField(
              controller: _note,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: "What's this subcategory about?",
                counterText: '',
              ),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const FormLabel('Preview'),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: ChummeSpace.s4,
                vertical: ChummeSpace.s3,
              ),
              decoration: BoxDecoration(
                color: _theme.color,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(18),
                  topRight: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                  bottomLeft: Radius.circular(4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? 'Subcategory Name' : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.titleSmall?.copyWith(
                      color: ChummePalette.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text('0 members', style: t.labelSmall?.copyWith(color: c.textOnBrand)),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
