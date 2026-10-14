import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/chat_languages.dart';

/// Picks the language messages are translated into. Port of RN
/// `LanguagePickerModal.tsx`.
///
/// A floating dialog in the middle of the screen (RN uses a bottom sheet).
/// Thirty languages scroll, so a tap stages a choice rather than closing; the
/// footer button commits it. Returns the code, or null if dismissed.
Future<String?> showLanguagePicker(BuildContext context, {required String selected}) {
  return showDialog<String>(
    context: context,
    builder: (context) {
      final c = context.chumme.colors;
      return Dialog(
        backgroundColor: c.surfaceCard,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: ChummeSpace.s4,
          vertical: ChummeSpace.s6,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ChummeRadius.lg),
          side: BorderSide(color: c.hairlineLight),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          // Leaves the chat visible around it, so it reads as part of the room.
          constraints: BoxConstraints(
            maxWidth: 440,
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: _LanguagePicker(selected: selected),
        ),
      );
    },
  );
}

class _LanguagePicker extends StatefulWidget {
  const _LanguagePicker({required this.selected});

  final String selected;

  @override
  State<_LanguagePicker> createState() => _LanguagePickerState();
}

class _LanguagePickerState extends State<_LanguagePicker> {
  late String _staged = widget.selected;
  final _query = TextEditingController();
  final _suggested = deviceChatLanguage(PlatformDispatcher.instance.locale);

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final query = _query.text.trim();
    final searching = query.isNotEmpty;
    final results = chatLanguages.where((l) => l.matches(query)).toList();
    final suggested = _suggested;
    final section = t.labelSmall?.copyWith(
      fontSize: 11,
      letterSpacing: 0.8,
      fontWeight: FontWeight.w600,
      color: c.textMuted,
    );

    Widget sectionLabel(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s1, 14, ChummeSpace.s1, 6),
      child: Text(text, style: section),
    );

    Widget row(ChatLanguage l, {String? detail, IconData? icon}) => _LanguageRow(
      title: l.native,
      detail: detail ?? (l.native == l.name ? null : l.name),
      icon: icon,
      selected: _staged == l.code,
      onTap: () => setState(() => _staged = l.code),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ChummeSpace.s4,
        ChummeSpace.s5,
        ChummeSpace.s4,
        ChummeSpace.s4,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(ChummeSpace.s1, 0, ChummeSpace.s1, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: ChummeSpace.s3,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: c.brandPrimary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(ChummeRadius.md),
                    border: Border.all(color: c.borderBrand),
                  ),
                  child: Icon(PhosphorIconsRegular.translate, size: 22, color: c.pink300),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text('Translation language', style: t.titleMedium),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tap “Translate” under a message to read it in this language.',
                        style: t.bodySmall?.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.pop(context),
                  color: c.textMuted,
                  icon: const Icon(PhosphorIconsBold.x, size: 20),
                ),
              ],
            ),
          ),
          TextField(
            controller: _query,
            onChanged: (_) => setState(() {}),
            autocorrect: false,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search languages',
              prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass, size: 18),
              suffixIcon: searching
                  ? IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => setState(_query.clear),
                      icon: const Icon(PhosphorIconsFill.xCircle, size: 18),
                    )
                  : null,
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(top: 6),
              children: [
                if (!searching && suggested != null) ...[
                  sectionLabel('SUGGESTED'),
                  row(
                    suggested,
                    icon: PhosphorIconsRegular.deviceMobile,
                    detail: suggested.native == suggested.name
                        ? 'Your device language'
                        : '${suggested.name} · Your device language',
                  ),
                ],
                if (!searching) sectionLabel('ALL LANGUAGES'),
                for (final l in results) row(l),
                if (results.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
                    child: Column(
                      spacing: 6,
                      children: [
                        Text(
                          'No match for “$query”',
                          textAlign: TextAlign.center,
                          style: t.titleSmall,
                        ),
                        Text(
                          'Try its English name, like “Spanish”, or its code, like “es”.',
                          textAlign: TextAlign.center,
                          style: t.bodySmall?.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: ChummeSpace.s3),
            child: ChummeButton(
              label: 'Translate to ${findChatLanguage(_staged)?.name ?? _staged}',
              onPressed: () => Navigator.pop(context, _staged),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({
    required this.title,
    required this.selected,
    required this.onTap,
    this.detail,
    this.icon,
  });

  final String title;
  final String? detail;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ChummeRadius.md),
      side: BorderSide(color: selected ? c.borderBrand : Colors.transparent),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        label: detail == null ? title : '$title, $detail',
        excludeSemantics: true,
        child: Material(
          color: selected ? c.brandPrimary.withValues(alpha: 0.1) : Colors.transparent,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: 10),
                child: Row(
                  spacing: ChummeSpace.s3,
                  children: [
                    if (icon != null)
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: c.glassSurfaceStrong,
                          borderRadius: BorderRadius.circular(ChummeRadius.sm),
                        ),
                        child: Icon(icon, size: 18, color: c.textSecondary),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: selected ? c.pink300 : c.textPrimary,
                            ),
                          ),
                          if (detail != null)
                            Text(
                              detail!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.bodySmall?.copyWith(fontSize: 12, color: c.textMuted),
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      selected ? PhosphorIconsFill.checkCircle : PhosphorIconsRegular.circle,
                      size: 22,
                      color: selected ? c.brandPrimary : c.textMuted.withValues(alpha: 0.6),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
