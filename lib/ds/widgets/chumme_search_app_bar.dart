import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../chumme_theme.dart';
import '../debouncer.dart';
import '../tokens.dart';

enum ChummeSearchAppBarTone {
  /// Brand fill with rounded bottom corners (RN `CommunityHeader`).
  brand,

  /// The screen's own dark ground, large title (RN Sports header).
  plain,
}

/// Tab header with a search toggle: the search button swaps the title for a
/// field, and closing the search clears it. [actions] sit before the search
/// button while the title shows. The back button appears on its own when
/// there's a page to go back to. A `GlobalKey<ChummeSearchAppBarState>`
/// reaches [ChummeSearchAppBarState.clear], for a "Clear search" button.
class ChummeSearchAppBar extends StatefulWidget implements PreferredSizeWidget {
  const ChummeSearchAppBar({
    super.key,
    required this.title,
    this.onSearchChanged,
    this.searchHint = 'Search',
    this.tone = ChummeSearchAppBarTone.brand,
    this.actions = const [],
    this.onSearchPressed,
  });

  final String title;

  /// The inline field's text, [searchDebounce] after the last key (at once
  /// when the search is closed). Unused with [onSearchPressed].
  final ValueChanged<String>? onSearchChanged;
  final String searchHint;
  final ChummeSearchAppBarTone tone;
  final List<Widget> actions;

  /// Replaces the inline field: the search button calls this instead (RN
  /// `onSearchPress`), e.g. to open a full-screen search.
  final VoidCallback? onSearchPressed;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + ChummeSpace.s2);

  @override
  State<ChummeSearchAppBar> createState() => ChummeSearchAppBarState();
}

class ChummeSearchAppBarState extends State<ChummeSearchAppBar> {
  final _query = TextEditingController();
  final _debounce = Debouncer();
  bool _searching = false;

  @override
  void dispose() {
    _debounce.cancel();
    _query.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _searching = !_searching);
    if (!_searching && _query.text.isNotEmpty) {
      _debounce.cancel();
      _query.clear();
      widget.onSearchChanged?.call('');
    }
  }

  /// Empties the field, which stays open for another try.
  void clear() {
    _debounce.cancel();
    _query.clear();
    widget.onSearchChanged?.call('');
  }

  void _changed(String text) => _debounce(() => widget.onSearchChanged?.call(text));

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final brand = widget.tone == ChummeSearchAppBarTone.brand;
    final fg = brand ? c.textOnBrand : c.textPrimary;

    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    );

    return AppBar(
      toolbarHeight: widget.preferredSize.height,
      backgroundColor: brand ? chumme.fills.brandBtn : c.bgApp,
      foregroundColor: fg,
      shape: brand
          ? const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(ChummeRadius.lg)),
            )
          : null,
      titleSpacing: brand ? ChummeSpace.s5 : ChummeSpace.s4,
      title: _searching
          ? TextField(
              controller: _query,
              autofocus: true,
              autocorrect: false,
              onChanged: _changed,
              textInputAction: TextInputAction.search,
              style: t.bodyLarge?.copyWith(color: fg),
              cursorColor: fg,
              decoration: InputDecoration(
                hintText: widget.searchHint,
                hintStyle: t.bodyLarge?.copyWith(color: fg.withValues(alpha: 0.6)),
                prefixIcon: Icon(
                  PhosphorIconsRegular.magnifyingGlass,
                  size: 18,
                  color: fg.withValues(alpha: 0.7),
                ),
                isDense: true,
                filled: true,
                fillColor: fg.withValues(alpha: 0.12),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: field,
                enabledBorder: field,
                focusedBorder: field.copyWith(
                  borderSide: BorderSide(color: fg.withValues(alpha: 0.4)),
                ),
              ),
            )
          : Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: brand
                  ? t.titleLarge
                  : t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: fg),
            ),
      actions: [
        if (!_searching) ...widget.actions,
        IconButton(
          tooltip: _searching ? 'Close search' : 'Search',
          onPressed: widget.onSearchPressed ?? _toggle,
          icon: Icon(_searching ? PhosphorIconsRegular.x : PhosphorIconsRegular.magnifyingGlass),
        ),
        const SizedBox(width: ChummeSpace.s2),
      ],
    );
  }
}
