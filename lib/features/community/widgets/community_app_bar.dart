import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';

/// Circles header with a search toggle. Port of RN
/// `modules/community/components/CommunityHeader.tsx`: brand fill, rounded
/// bottom corners, and a search button that swaps the title for a field.
/// Closing the search clears it.
///
/// The back button appears on its own when there's a page to go back to.
class CommunityAppBar extends StatefulWidget implements PreferredSizeWidget {
  const CommunityAppBar({
    super.key,
    required this.title,
    required this.onSearchChanged,
    this.searchHint = 'Search circles...',
  });

  final String title;
  final ValueChanged<String> onSearchChanged;
  final String searchHint;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + ChummeSpace.s2);

  @override
  State<CommunityAppBar> createState() => _CommunityAppBarState();
}

class _CommunityAppBarState extends State<CommunityAppBar> {
  final _query = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _searching = !_searching);
    if (!_searching && _query.text.isNotEmpty) {
      _query.clear();
      widget.onSearchChanged('');
    }
  }

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;

    return AppBar(
      toolbarHeight: widget.preferredSize.height,
      backgroundColor: chumme.fills.brandBtn,
      foregroundColor: c.textOnBrand,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(ChummeRadius.lg)),
      ),
      titleSpacing: ChummeSpace.s5,
      title: _searching
          ? TextField(
              controller: _query,
              autofocus: true,
              onChanged: widget.onSearchChanged,
              textInputAction: TextInputAction.search,
              style: t.bodyLarge?.copyWith(color: c.textOnBrand),
              cursorColor: c.textOnBrand,
              decoration: InputDecoration(
                hintText: widget.searchHint,
                hintStyle: t.bodyLarge?.copyWith(color: c.textOnBrand.withValues(alpha: 0.6)),
                prefixIcon: Icon(
                  PhosphorIconsRegular.magnifyingGlass,
                  size: 18,
                  color: c.textOnBrand.withValues(alpha: 0.7),
                ),
                isDense: true,
                filled: true,
                fillColor: c.textOnBrand.withValues(alpha: 0.12),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: c.textOnBrand.withValues(alpha: 0.4)),
                ),
              ),
            )
          : Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleLarge),
      actions: [
        IconButton(
          tooltip: _searching ? 'Close search' : 'Search',
          onPressed: _toggle,
          icon: Icon(_searching ? PhosphorIconsRegular.x : PhosphorIconsRegular.magnifyingGlass),
        ),
        const SizedBox(width: ChummeSpace.s2),
      ],
    );
  }
}
