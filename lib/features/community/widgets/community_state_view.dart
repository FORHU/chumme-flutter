import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';

/// Centered empty / error state for the Circles screens and the chat room.
class CommunityStateView extends StatelessWidget {
  const CommunityStateView({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(ChummeSpace.s6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: ChummeSpace.s1,
          children: [
            Icon(icon, size: 40, color: c.textMuted),
            const SizedBox(height: ChummeSpace.s2),
            Text(
              title,
              textAlign: TextAlign.center,
              style: t.titleSmall?.copyWith(color: c.textSecondary),
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: t.bodySmall?.copyWith(color: c.textMuted),
              ),
            if (onRetry != null) ...[
              const SizedBox(height: ChummeSpace.s3),
              FilledButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ],
        ),
      ),
    );
  }
}

/// Placeholder rows while a Circles list loads, so the screen doesn't blank
/// out behind a spinner (RN `SubcategoryGridSkeleton`). Pulses gently; holds
/// still under reduced motion.
class CircleListSkeleton extends StatefulWidget {
  const CircleListSkeleton({super.key});

  @override
  State<CircleListSkeleton> createState() => _CircleListSkeletonState();
}

class _CircleListSkeletonState extends State<CircleListSkeleton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: ChummeMotion.pulse);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: c.textPrimary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
    );

    return Semantics(
      label: 'Loading circles',
      child: ExcludeSemantics(
        child: FadeTransition(
          opacity: Tween(
            begin: 0.5,
            end: 1.0,
          ).animate(CurvedAnimation(parent: _pulse, curve: ChummeMotion.pulseCurve)),
          child: ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(ChummeSpace.s4),
            itemCount: 6,
            separatorBuilder: (_, _) => const SizedBox(height: ChummeSpace.s3),
            itemBuilder: (_, _) => Container(
              padding: const EdgeInsets.all(ChummeSpace.s4),
              decoration: BoxDecoration(
                color: c.surfaceCard,
                borderRadius: BorderRadius.circular(ChummeRadius.md),
                border: Border.all(color: c.borderSubtle),
              ),
              child: Row(
                spacing: ChummeSpace.s4,
                children: [
                  bar(44, 44),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: ChummeSpace.s2,
                    children: [bar(140, 14), bar(90, 12)],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
