import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../chumme_theme.dart';
import '../tokens.dart';
import 'chumme_pressable.dart';

/// One tab of a [ChummeBottomNav].
@immutable
class ChummeBottomNavItem {
  const ChummeBottomNavItem({required this.icon, required this.selectedIcon, required this.label});

  /// Shown while idle (outline).
  final IconData icon;

  /// Shown while selected (filled).
  final IconData selectedIcon;
  final String label;
}

/// RN `components/bottom-nav/BottomNav` + `TabItem`: a borderless row of icon
/// over label, fading up from transparent to black, the selected tab in the
/// brand colour and the rest dimmed.
///
/// RN floats the bar over the screen (`position: absolute`) and screens pad for
/// its height. Here it takes its own layout space in `Scaffold.bottomNavigationBar`
/// so no screen has to; the gradient fades over that strip only. The Circles
/// globe is the exception and runs under it (see `HomeShell.navOverContent`).
///
/// Hides while the keyboard is up, like RN.
///
/// Light mode isn't in RN. The black fade would be a grey smear on a pale
/// page, so the bar is a solid card surface with a hairline on top, and the
/// idle tabs are muted text at full strength: the dark bar's 0.55 colour and
/// 0.45 dim together leave about 25% of the ink, which is unreadable on white.
class ChummeBottomNav extends StatelessWidget {
  const ChummeBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelected,
  });

  final List<ChummeBottomNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelected;

  /// RN's gradient shape (`[transparent, black@.35, black@.82, black]` at these
  /// stops), lighter so the Circles globe shows through the bar.
  static final _fade = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      ChummePalette.black.withValues(alpha: 0),
      ChummePalette.black.withValues(alpha: 0.25),
      ChummePalette.black.withValues(alpha: 0.6),
      ChummePalette.black.withValues(alpha: 0.8),
    ],
    stops: const [0, 0.25, 0.6, 1],
  );

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) return const SizedBox.shrink();

    // RN: paddingBottom is max(inset, 8) + 8.
    final bottomPad = MediaQuery.paddingOf(context).bottom.clamp(ChummeSpace.s2, double.infinity);
    final c = context.chumme.colors;
    final light = Theme.brightnessOf(context) == Brightness.light;
    return DecoratedBox(
      decoration: light
          ? BoxDecoration(
              color: c.surfaceCard,
              border: Border(top: BorderSide(color: c.borderSubtle)),
            )
          : BoxDecoration(gradient: _fade),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          ChummeSpace.s2,
          // RN tabRow paddingTop. The 40 above it is the fade-through strip,
          // which isn't needed when the bar isn't overlaying content.
          10,
          ChummeSpace.s2,
          bottomPad + ChummeSpace.s2,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            // Loose, so tabs keep their own width; only large text makes them
            // shrink to an equal share and clip their labels.
            for (var i = 0; i < items.length; i++)
              Flexible(
                child: _TabItem(
                  item: items[i],
                  selected: i == currentIndex,
                  onPressed: () => onSelected(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TabItem extends StatefulWidget {
  const _TabItem({required this.item, required this.selected, required this.onPressed});

  final ChummeBottomNavItem item;
  final bool selected;
  final VoidCallback onPressed;

  @override
  State<_TabItem> createState() => _TabItemState();
}

class _TabItemState extends State<_TabItem> with SingleTickerProviderStateMixin {
  static const _iconSize = 24.0;
  static const _iconBox = 28.0;
  static const _selectedScale = 1.06;
  static const _idleAlpha = 0.55;
  // Reanimated withSpring({ damping: 14, stiffness: 200 }), mass 1.
  static const _spring = SpringDescription(mass: 1, stiffness: 200, damping: 14);
  // RN withTiming(…, { duration: 180 }).
  static const _fadeDuration = Duration(milliseconds: 180);

  // Holds the icon scale itself, so it needs to overshoot 0..1.
  late final AnimationController _scale = AnimationController.unbounded(
    vsync: this,
    value: widget.selected ? _selectedScale : 1,
  );
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(_TabItem old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected) return;
    final target = widget.selected ? _selectedScale : 1.0;
    if (_reduceMotion) {
      _scale.value = target;
    } else {
      _scale.animateWith(SpringSimulation(_spring, _scale.value, target, _scale.velocity));
    }
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final light = Theme.brightnessOf(context) == Brightness.light;
    final color = widget.selected
        ? c.brandPrimary
        : light
        ? c.textMuted
        : c.textPrimary.withValues(alpha: _idleAlpha);
    final label = Theme.of(context).textTheme.labelSmall!.copyWith(
      color: color,
      fontSize: ChummeType.caption,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.2,
      height: 14 / ChummeType.caption,
    );

    return Semantics(
      selected: widget.selected,
      child: ChummePressable(
        onPressed: widget.onPressed,
        semanticLabel: widget.item.label,
        focusShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ChummeRadius.sm)),
        // RN TouchableOpacity dims on press (0.7); it doesn't scale.
        pressedScale: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 56, minHeight: kMinInteractiveDimension),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: ChummeSpace.s1),
            child: AnimatedOpacity(
              // RN dims both icon and label to 0.45 on top of the 0.55 colour.
              opacity: widget.selected || light ? 1 : 0.45,
              duration: _reduceMotion ? Duration.zero : _fadeDuration,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: _iconBox,
                    child: Center(
                      child: AnimatedBuilder(
                        animation: _scale,
                        builder: (_, child) => Transform.scale(scale: _scale.value, child: child),
                        child: Icon(
                          widget.selected ? widget.item.selectedIcon : widget.item.icon,
                          size: _iconSize,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: ChummeSpace.s1),
                  Text(widget.item.label, style: label, maxLines: 1, overflow: TextOverflow.clip),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
