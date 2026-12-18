import 'package:flutter/widgets.dart';

/// Tells [onChanged] how much of [child] is inside its scroll view's viewport
/// (0..1), as the list scrolls or the layout moves. Outside a scroll view the
/// screen is the viewport.
///
/// Measured from the render boxes after each frame it is built in and on
/// every scroll; no timers, so it doesn't hold up tests.
class ViewportVisibility extends StatefulWidget {
  const ViewportVisibility({super.key, required this.onChanged, required this.child});

  final ValueChanged<double> onChanged;
  final Widget child;

  @override
  State<ViewportVisibility> createState() => _ViewportVisibilityState();
}

class _ViewportVisibilityState extends State<ViewportVisibility> {
  ScrollPosition? _position;
  double? _last;
  bool _scheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _position) {
      _position?.removeListener(_schedule);
      _position = position?..addListener(_schedule);
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_schedule);
    super.dispose();
  }

  /// Measures after the coming frame: a scroll notifies before the list has
  /// laid its children out at the new offset.
  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      _measure();
    });
  }

  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize || box.size.isEmpty) return;

    final Rect viewport;
    final scrollBox = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (scrollBox is RenderBox && scrollBox.attached && scrollBox.hasSize) {
      viewport = scrollBox.localToGlobal(Offset.zero) & scrollBox.size;
    } else {
      viewport = Offset.zero & MediaQuery.sizeOf(context);
    }
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final overlap = rect.intersect(viewport);
    final fraction = overlap.isEmpty || overlap.width <= 0 || overlap.height <= 0
        ? 0.0
        : (overlap.width * overlap.height) / (rect.width * rect.height);

    final last = _last;
    if (last != null && (last - fraction).abs() < 0.02) return;
    _last = fraction;
    widget.onChanged(fraction);
  }

  @override
  Widget build(BuildContext context) {
    _schedule();
    return widget.child;
  }
}
