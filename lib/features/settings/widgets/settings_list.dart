import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';

/// List pieces shared by every Settings screen. Port of RN
/// `modules/settings/components/SettingsList.tsx`: borderless rows that only
/// show their shape under a press, large section headings, and hairline
/// separators between groups.

class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s6, 18, ChummeSpace.s6, ChummeSpace.s2),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: t.titleMedium?.copyWith(
            fontSize: ChummeType.subtitle,
            fontWeight: ChummeType.bold,
            color: context.chumme.colors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class SettingsSeparator extends StatelessWidget {
  const SettingsSeparator({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s6, vertical: ChummeSpace.s2),
    child: Divider(height: 1, color: context.chumme.colors.hairlineLight),
  );
}

/// One row: icon, label (+ subtitle), an optional value on the right, then a
/// chevron when it navigates. [trailing] replaces value and chevron.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.label,
    this.icon,
    this.subtitle,
    this.value,
    this.valueMuted = false,
    this.trailing,
    this.destructive = false,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final String? subtitle;

  /// Right-aligned, e.g. an audience ("Followers") or a count.
  final String? value;

  /// Grey instead of brand pink, for counts.
  final bool valueMuted;
  final Widget? trailing;
  final bool destructive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final error = Theme.of(context).colorScheme.error;
    final tint = destructive ? error : c.pink300;
    final v = value;

    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: 13),
      child: Row(
        spacing: 14,
        children: [
          if (icon != null) SizedBox(width: 26, child: Icon(icon, size: 22, color: tint)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  label,
                  style: t.bodyLarge?.copyWith(
                    fontSize: ChummeType.subtitle,
                    fontWeight: FontWeight.w500,
                    color: destructive ? error : c.textPrimary,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: t.bodySmall?.copyWith(
                      fontSize: ChummeType.bodySm,
                      height: 1.35,
                      color: c.textMuted,
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else ...[
            if (v != null)
              Text(
                v,
                style: valueMuted
                    ? t.bodyMedium?.copyWith(
                        color: c.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      )
                    : t.bodyMedium?.copyWith(color: c.pink300, fontWeight: FontWeight.w600),
              ),
            if (onTap != null)
              ExcludeSemantics(
                child: Icon(PhosphorIconsBold.caretRight, size: 16, color: c.textMuted),
              ),
          ],
        ],
      ),
    );

    if (onTap == null) return _inset(row);
    return _inset(
      Semantics(
        // A switch row is already announced as a toggle.
        button: trailing == null,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(ChummeRadius.md),
          child: row,
        ),
      ),
    );
  }

  static Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
    child: child,
  );
}

/// A row with a switch. The whole row toggles it, not just the switch (RN only
/// takes taps on the pill), and a screen reader hears one toggle.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon,
    this.subtitle,
  });

  final String label;
  final bool value;

  /// Null disables the row.
  final ValueChanged<bool>? onChanged;
  final IconData? icon;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return MergeSemantics(
      child: SettingsRow(
        label: label,
        icon: icon,
        subtitle: subtitle,
        onTap: change == null ? null : () => change(!value),
        trailing: Switch(value: value, onChanged: change),
      ),
    );
  }
}

/// The newest change to device settings didn’t reach storage.
class SaveFailedBanner extends StatelessWidget {
  const SaveFailedBanner({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    final t = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.fromLTRB(ChummeSpace.s4, 0, ChummeSpace.s4, ChummeSpace.s2),
        padding: const EdgeInsets.only(left: ChummeSpace.s3),
        decoration: BoxDecoration(
          color: error.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(ChummeRadius.sm),
        ),
        child: Row(
          spacing: ChummeSpace.s2,
          children: [
            Icon(PhosphorIconsRegular.warningCircle, size: 18, color: error),
            Expanded(child: Text('Your latest changes weren’t saved.', style: t.bodySmall)),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

/// A Settings screen's headings and rows while its saved choices load.
class SettingsListSkeleton extends StatelessWidget {
  const SettingsListSkeleton({super.key, required this.label});

  /// e.g. "Loading privacy settings".
  final String label;

  static const _widths = [0.55, 0.4, 0.62, 0.48, 0.36];

  @override
  Widget build(BuildContext context) => ChummeSkeleton(
    label: label,
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: ChummeSpace.s2),
      children: [
        for (final rows in const [2, 3]) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(ChummeSpace.s6, 18, ChummeSpace.s6, ChummeSpace.s2),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: ChummeSkeletonBar(width: 150, height: 18),
            ),
          ),
          for (var i = 0; i < rows; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s6, vertical: 13),
              child: Row(
                spacing: 14,
                children: [
                  const ChummeSkeletonBar(width: 24, height: 24),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FractionallySizedBox(
                        widthFactor: _widths[(rows * 2 + i) % _widths.length],
                        child: const ChummeSkeletonBar(height: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    ),
  );
}
