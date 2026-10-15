import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import 'legal_acceptance.dart';
import 'markdown_view.dart';

/// Terms of Service or Privacy Policy. Port of RN
/// `modules/settings/legal/LegalDocumentScreen.tsx`.
///
/// From Settings, a footer records that you agree to the current version (on
/// this device). [readOnly] hides it: signup opens these that way, since its
/// own checkbox is where you agree.
///
/// Added over RN: the text can be selected, so the contact email and the
/// providers' policy links can be copied.
class LegalDocumentScreen extends StatelessWidget {
  const LegalDocumentScreen({super.key, required this.doc, this.readOnly = false});

  final LegalDoc doc;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(doc.title),
        shape: Border(bottom: BorderSide(color: context.chumme.colors.hairlineFaint)),
      ),
      body: Column(
        children: [
          Expanded(
            // The scrollbar stays: it's the only sense of position in a long
            // document.
            child: Scrollbar(
              child: SelectionArea(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    ChummeSpace.s6,
                    ChummeSpace.s4,
                    ChummeSpace.s6,
                    ChummeSpace.s8,
                  ),
                  children: [
                    // A readable measure on tablets.
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: MarkdownView(doc.markdown),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!readOnly) _AgreeFooter(doc: doc),
        ],
      ),
    );
  }
}

class _AgreeFooter extends ConsumerStatefulWidget {
  const _AgreeFooter({required this.doc});

  final LegalDoc doc;

  @override
  ConsumerState<_AgreeFooter> createState() => _AgreeFooterState();
}

class _AgreeFooterState extends ConsumerState<_AgreeFooter> {
  bool _checked = false;
  bool _saving = false;

  Future<void> _agree() async {
    setState(() => _saving = true);
    try {
      await ref.read(legalAcceptanceProvider(widget.doc).notifier).agree();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Couldn’t save that. Please try again.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final acceptance = ref.watch(legalAcceptanceProvider(widget.doc));
    final saved = acceptance.value;
    // Agreeing to an older version doesn't count.
    final agreed = saved != null && saved.version == widget.doc.version;

    final Widget content;
    if (acceptance.isLoading) {
      content = const SizedBox(height: 48);
    } else if (agreed) {
      content = Semantics(
        container: true,
        child: Row(
          spacing: ChummeSpace.s2,
          children: [
            Icon(PhosphorIconsFill.checkCircle, size: 22, color: c.biasMint),
            Expanded(
              child: Text(
                'You agreed on ${MaterialLocalizations.of(context).formatMediumDate(saved.acceptedAt.toLocal())}',
                style: t.bodyMedium?.copyWith(color: c.textSecondary),
              ),
            ),
          ],
        ),
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ChummeSpace.s3,
        children: [
          CheckboxListTile(
            value: _checked,
            onChanged: _saving ? null : (v) => setState(() => _checked = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text.rich(
              TextSpan(
                text: 'I have read and agree to the ',
                children: [
                  TextSpan(
                    text: widget.doc.title,
                    style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              style: t.bodyMedium?.copyWith(color: c.textSecondary),
            ),
          ),
          ChummeButton(
            label: 'Agree',
            size: ChummeButtonSize.lg,
            loading: _saving,
            onPressed: _checked ? _agree : null,
          ),
        ],
      );
    }

    // A Material, not a coloured box, so the checkbox row's ripple shows.
    return Material(
      color: c.bgApp,
      shape: Border(top: BorderSide(color: c.hairlineFaint)),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: ChummeSpace.s3),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, ChummeSpace.s3, ChummeSpace.s5, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: SizedBox(width: double.infinity, child: content),
            ),
          ),
        ),
      ),
    );
  }
}
