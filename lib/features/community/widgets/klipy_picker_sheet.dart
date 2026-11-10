import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/debouncer.dart';
import '../../../ds/sheets.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/klipy_repository.dart';

/// What the user picked, and what they had searched for (KLIPY's share
/// tracking wants it).
typedef KlipyPick = ({KlipyItem item, String query});

/// The GIF and sticker picker behind the composer's GIF button: trending
/// first, then search, two tabs. Returns what was picked, or null.
Future<KlipyPick?> showKlipyPicker(BuildContext context) => showChummeSheet<KlipyPick>(
  context,
  maxHeightFactor: 0.8,
  builder: (_) => const KlipyPicker(),
);

class KlipyPicker extends ConsumerStatefulWidget {
  const KlipyPicker({super.key});

  @override
  ConsumerState<KlipyPicker> createState() => _KlipyPickerState();
}

class _KlipyPickerState extends ConsumerState<KlipyPicker> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  final _debounce = Debouncer();

  KlipyKind _kind = KlipyKind.gif;
  final _items = <KlipyItem>[];
  int _page = 0;
  bool _hasNext = true;
  bool _loading = false;
  String? _error;

  /// Bumped on every new search, so a slow older page can't land in it.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _restart();
  }

  @override
  void dispose() {
    _debounce.cancel();
    _scroll.dispose();
    _query.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 400) _loadMore();
  }

  void _restart() {
    _generation++;
    setState(() {
      _items.clear();
      _page = 0;
      _hasNext = true;
      _loading = false;
      _error = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasNext) return;
    final generation = _generation;
    setState(() => _loading = true);
    try {
      final page = await ref
          .read(klipyRepositoryProvider)
          .browse(_kind, query: _query.text, page: _page + 1);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items.addAll(page.items);
        _page++;
        _hasNext = page.hasNext && page.items.isNotEmpty;
        _loading = false;
      });
    } on KlipyException catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  void _pick(KlipyItem item) => Navigator.pop(context, (item: item, query: _query.text.trim()));

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final isSticker = _kind == KlipyKind.sticker;

    final Widget results;
    if (_error != null && _items.isEmpty) {
      results = ChummeStateView(
        icon: PhosphorIconsRegular.cloudX,
        title: _error!,
        onRetry: _restart,
      );
    } else if (_items.isEmpty && !_loading) {
      final q = _query.text.trim();
      results = ChummeStateView(
        icon: PhosphorIconsRegular.magnifyingGlass,
        title: q.isEmpty ? 'Nothing trending right now' : 'Nothing for “$q”',
        subtitle: q.isEmpty ? 'Try searching instead.' : 'Try another word.',
      );
    } else {
      results = GridView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(ChummeSpace.s3, 0, ChummeSpace.s3, ChummeSpace.s3),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: isSticker ? 4 : 2,
          mainAxisSpacing: ChummeSpace.s2,
          crossAxisSpacing: ChummeSpace.s2,
          childAspectRatio: isSticker ? 1 : 1.25,
        ),
        // A trailing cell for the spinner while the next page loads.
        itemCount: _items.length + (_loading ? 1 : 0),
        itemBuilder: (context, i) {
          if (i >= _items.length) {
            return Center(
              child: SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2, color: c.textMuted),
              ),
            );
          }
          final item = _items[i];
          return _Cell(item: item, onTap: () => _pick(item));
        },
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(ChummeSpace.s3, 0, ChummeSpace.s3, ChummeSpace.s2),
          child: TextField(
            controller: _query,
            autocorrect: false,
            textInputAction: TextInputAction.search,
            onChanged: (_) => _debounce(_restart),
            onSubmitted: (_) {
              _debounce.cancel();
              _restart();
            },
            decoration: InputDecoration(
              // KLIPY requires this exact placeholder.
              hintText: 'Search KLIPY',
              prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass, size: 19),
              isDense: true,
              filled: true,
              fillColor: c.surfaceCardHover,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(ChummeRadius.pill),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(ChummeSpace.s3, 0, ChummeSpace.s3, ChummeSpace.s2),
          child: SegmentedButton<KlipyKind>(
            segments: const [
              ButtonSegment(value: KlipyKind.gif, label: Text('GIFs')),
              ButtonSegment(value: KlipyKind.sticker, label: Text('Stickers')),
            ],
            selected: {_kind},
            showSelectedIcon: false,
            onSelectionChanged: (s) {
              setState(() => _kind = s.first);
              _restart();
            },
          ),
        ),
        Flexible(child: results),
        Padding(
          padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
          child: Text(
            'Powered by KLIPY',
            textAlign: TextAlign.center,
            style: t.labelSmall?.copyWith(color: c.textMuted, fontSize: ChummeType.caption),
          ),
        ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.item, required this.onTap});

  final KlipyItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final isSticker = item.kind == KlipyKind.sticker;
    return Semantics(
      button: true,
      label: 'Send ${item.kind.label.toLowerCase()}${item.title.isEmpty ? '' : ': ${item.title}'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ColoredBox(
            color: isSticker ? c.surfaceCardHover.withValues(alpha: 0) : c.surfaceCardHover,
            child: Image.network(
              item.previewUrl,
              fit: isSticker ? BoxFit.contain : BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) =>
                  Icon(PhosphorIconsRegular.imageBroken, color: c.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}
