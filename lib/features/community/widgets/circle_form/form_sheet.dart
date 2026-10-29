import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/sheets.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';

/// Opens a create form as a bottom sheet that rides above the keyboard
/// (RN's centred `Modal` card). Returns what the form pops with.
Future<T?> showFormSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showChummeSheet<T>(context, builder: builder);

/// The frame every create form shares: title with close, scrolling fields,
/// and the submit button pinned under them.
class FormSheetScaffold extends StatelessWidget {
  const FormSheetScaffold({
    super.key,
    required this.title,
    required this.children,
    required this.submitLabel,
    required this.onSubmit,
    this.busy = false,
  });

  final String title;
  final List<Widget> children;
  final String submitLabel;

  /// Null while the form can't be submitted yet.
  final VoidCallback? onSubmit;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: t.titleLarge)),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(PhosphorIconsRegular.x),
              ),
            ],
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: ChummeSpace.s2, bottom: ChummeSpace.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: ChummeSpace.s5,
                children: children,
              ),
            ),
          ),
          ChummeButton(
            label: submitLabel,
            onPressed: busy ? null : onSubmit,
            loading: busy,
            size: ChummeButtonSize.lg,
          ),
        ],
      ),
    );
  }
}

/// A form field's label, with an optional right-hand note (a counter).
class FormLabel extends StatelessWidget {
  const FormLabel(this.text, {super.key, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: t.labelLarge?.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600),
            ),
          ),
          if (trailing != null) Text(trailing!, style: t.labelSmall?.copyWith(color: c.textMuted)),
        ],
      ),
    );
  }
}

/// A segmented button's label: one line, shrunk to fit a narrow segment
/// rather than broken mid-word.
class SegmentLabel extends StatelessWidget {
  const SegmentLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, softWrap: false));
}
