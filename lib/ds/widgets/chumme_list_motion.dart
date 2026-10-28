import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens.dart';

/// Animates rows coming and going in the list below it, by id. Give it every
/// row's id on each build: an id that wasn't there last time grows in
/// ([ChummeAppear]); rows present on the first build, or only scrolling into
/// view, don't move. Removing is up to the caller: play [leave] first, then
/// drop the row, so the list never holds a row the data doesn't.
///
/// Works under a reorderable list too, where `AnimatedList` can't go: a drag
/// keeps its own animation, and only arrivals and departures move.
class ChummeListMotion extends StatefulWidget {
  const ChummeListMotion({super.key, required this.ids, required this.child});

  final Iterable<Object> ids;
  final Widget child;

  /// Plays out the row [id] in the nearest [ChummeListMotion] above
  /// [context]. Completes at once when there's no such row on screen.
  static Future<void> leave(BuildContext context, Object id) =>
      context.findAncestorStateOfType<_ChummeListMotionState>()?._rows[id]?.leave() ??
      Future.value();

  @override
  State<ChummeListMotion> createState() => _ChummeListMotionState();
}

class _ChummeListMotionState extends State<ChummeListMotion> {
  late Set<Object> _known;

  /// Arrived and not yet shown. A row takes its id out as it grows in, so
  /// one rebuilt later (a builder list remakes a moved row) just sits there.
  Set<Object> _fresh = {};
  final _rows = <Object, ChummeAppearState>{};

  @override
  void initState() {
    super.initState();
    _known = widget.ids.toSet();
  }

  @override
  void didUpdateWidget(ChummeListMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    final now = widget.ids.toSet();
    if (setEquals(now, _known)) return;
    _fresh = now.difference(_known);
    _known = now;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// One row under a [ChummeListMotion]: grows and fades in when its [id] is
/// new, and plays out on [leave]. Plain [child] with reduced motion on.
class ChummeAppear extends StatefulWidget {
  const ChummeAppear({
    super.key,
    required this.id,
    required this.child,
    this.from = 0.3,
    this.arriving,
  });

  final Object id;
  final Widget child;

  /// Overrides what [ChummeListMotion] says, for a list that knows better
  /// (a chat, where the server's copy replaces your own bubble under a new
  /// id and mustn't arrive twice).
  final bool? arriving;

  /// How far it slides in, in row heights. Positive is from below.
  final double from;

  /// Plays out the row [context] is in, before it's removed.
  static Future<void> leave(BuildContext context) =>
      context.findAncestorStateOfType<ChummeAppearState>()?.leave() ?? Future.value();

  @override
  State<ChummeAppear> createState() => ChummeAppearState();
}

class ChummeAppearState extends State<ChummeAppear> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: ChummeMotion.state);
  late final _curve = CurvedAnimation(parent: _controller, curve: ChummeMotion.stateCurve);
  _ChummeListMotionState? _list;

  @override
  void initState() {
    super.initState();
    _list = context.findAncestorStateOfType<_ChummeListMotionState>();
    _list?._rows[widget.id] = this;
    final arriving = widget.arriving ?? _list?._fresh.remove(widget.id) ?? false;
    if (arriving) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) _controller.value = 1;
  }

  @override
  void didUpdateWidget(ChummeAppear oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id == widget.id) return;
    if (_list?._rows[oldWidget.id] == this) _list!._rows.remove(oldWidget.id);
    _list?._rows[widget.id] = this;
  }

  @override
  void dispose() {
    if (_list?._rows[widget.id] == this) _list!._rows.remove(widget.id);
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> leave() async {
    if (!mounted || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) return;
    await _controller.reverse().orCancel.catchError((_) {});
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: _curve,
    alignment: Alignment.topCenter,
    child: FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween(begin: Offset(0, widget.from), end: Offset.zero).animate(_curve),
        child: widget.child,
      ),
    ),
  );
}
