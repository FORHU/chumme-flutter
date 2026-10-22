import 'package:flutter/material.dart';

import '../chumme_theme.dart';
import '../tokens.dart';

/// The press behaviour every tappable DS widget shares: dip on press, fade when
/// disabled, keyboard focus outline, Enter/Space to activate, and one semantics
/// node. RN does this per component with `Pressable` style callbacks.
///
/// Inert when [onPressed] is null or [enabled] is false. Only a null
/// [onPressed] dims, so a busy control ([enabled] false) can stay at full
/// strength, like RN Button `loading`.
///
/// A quick tap lifts before the press-in finishes; the dip still plays out in
/// full before releasing, so taps are as visible as long presses. Reduced
/// motion keeps the opacity change and drops the scale.
class ChummePressable extends StatefulWidget {
  const ChummePressable({
    super.key,
    required this.onPressed,
    required this.focusShape,
    required this.child,
    this.onLongPress,
    this.longPressHint,
    this.enabled = true,
    this.pressedScale = ChummeMotion.pressScale,
    this.semanticLabel,
    this.semanticValue,
    this.tapPadding = EdgeInsets.zero,
  });

  final VoidCallback? onPressed;

  /// A secondary action on hold (delete, options). Screen readers get it as a
  /// long-press action, described by [longPressHint].
  final VoidCallback? onLongPress;
  final String? longPressHint;
  final bool enabled;

  /// Outline of the focus ring, drawn just outside the child. Match the
  /// child's own shape.
  final OutlinedBorder focusShape;

  final double pressedScale;

  /// Replaces the child's semantics. Leave null to merge the child's text into
  /// one button, like an RN `Pressable` (accessible by default).
  final String? semanticLabel;
  final String? semanticValue;

  /// Transparent band around the child that also takes the tap, to reach the
  /// 48dp target on small controls. Unlike RN `hitSlop` it takes layout space,
  /// as Material's padded tap targets do.
  final EdgeInsetsGeometry tapPadding;

  final Widget child;

  /// Material's tap-target rule for a control whose visual box is [size]: pad
  /// each axis up to 48dp when the theme asks for padded targets.
  static EdgeInsets tapPaddingFor(BuildContext context, Size size) {
    if (Theme.of(context).materialTapTargetSize != MaterialTapTargetSize.padded) {
      return EdgeInsets.zero;
    }
    double pad(double extent) =>
        extent >= kMinInteractiveDimension ? 0 : (kMinInteractiveDimension - extent) / 2;
    return EdgeInsets.symmetric(horizontal: pad(size.width), vertical: pad(size.height));
  }

  /// Press progress (0 at rest, 1 fully pressed) of the nearest pressable
  /// above [context], for details that react to the press: a chevron nudging
  /// toward where the tap goes, an icon lifting. Always 0 outside a pressable
  /// and under reduced motion.
  static Animation<double> pressOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PressScope>()?.press ?? kAlwaysDismissedAnimation;

  @override
  State<ChummePressable> createState() => _ChummePressableState();
}

class _PressScope extends InheritedWidget {
  const _PressScope({required this.press, required super.child});

  final Animation<double> press;

  @override
  bool updateShouldNotify(_PressScope old) => old.press != press;
}

class _ChummePressableState extends State<ChummePressable> with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: ChummeMotion.press,
  )..addStatusListener(_onPressStatus);
  late final CurvedAnimation _pressCurve = CurvedAnimation(
    parent: _press,
    curve: ChummeMotion.pressCurve,
    // Ease out on release too, like RN's withTiming back to 1.
    reverseCurve: ChummeMotion.pressCurve.flipped,
  );

  bool _held = false;
  bool _focused = false;
  bool _reduceMotion = false;

  bool get _active => widget.onPressed != null && widget.enabled;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _press.duration = _reduceMotion ? Duration.zero : ChummeMotion.press;
  }

  @override
  void didUpdateWidget(ChummePressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Went busy or disabled mid-press: the tap callbacks are gone, so let go
    // here or the child stays shrunk.
    if (!_active) _release();
  }

  @override
  void dispose() {
    _pressCurve.dispose();
    _press.dispose();
    super.dispose();
  }

  void _onPressStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_held) _press.reverse();
  }

  void _hold() {
    _held = true;
    _press.forward();
  }

  void _release() {
    _held = false;
    if (_press.status == AnimationStatus.completed) _press.reverse();
  }

  @override
  Widget build(BuildContext context) {
    Widget surface = _PressScope(
      press: _reduceMotion ? kAlwaysDismissedAnimation : _pressCurve,
      child: widget.child,
    );
    if (_focused) {
      surface = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: widget.focusShape.copyWith(
            side: BorderSide(
              color: context.chumme.colors.brandPrimary,
              width: 2,
              strokeAlign: BorderSide.strokeAlignOutside,
            ),
          ),
        ),
        child: surface,
      );
    }

    final animated = AnimatedOpacity(
      opacity: widget.onPressed == null ? ChummeOpacity.disabled : 1,
      duration: _reduceMotion ? Duration.zero : ChummeMotion.state,
      curve: ChummeMotion.stateCurve,
      child: AnimatedBuilder(
        animation: _pressCurve,
        builder: (context, child) {
          final p = _pressCurve.value;
          return Opacity(
            opacity: 1 - (1 - ChummeOpacity.pressed) * p,
            child: _reduceMotion
                ? child
                : Transform.scale(scale: 1 - (1 - widget.pressedScale) * p, child: child),
          );
        },
        child: surface,
      ),
    );

    final interactive = FocusableActionDetector(
      enabled: _active,
      mouseCursor: _active ? SystemMouseCursors.click : MouseCursor.defer,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onPressed?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _active ? (_) => _hold() : null,
        onTapUp: _active ? (_) => _release() : null,
        onTapCancel: _active ? _release : null,
        onTap: _active ? widget.onPressed : null,
        onLongPress: _active && widget.onLongPress != null
            ? () {
                _release();
                widget.onLongPress!();
              }
            : null,
        child: Padding(padding: widget.tapPadding, child: animated),
      ),
    );

    final labelled = widget.semanticLabel != null;
    final semantics = Semantics(
      button: true,
      enabled: _active,
      label: widget.semanticLabel,
      value: widget.semanticValue,
      onTap: _active ? widget.onPressed : null,
      onLongPress: _active ? widget.onLongPress : null,
      onLongPressHint: widget.longPressHint,
      excludeSemantics: labelled,
      child: interactive,
    );
    return labelled ? semantics : MergeSemantics(child: semantics);
  }
}
