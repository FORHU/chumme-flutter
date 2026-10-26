import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../data/circle_drafts.dart';
import 'form_sheet.dart';

/// "Choose Color Theme": a row of swatches, the picked one ticked (RN
/// `ColorPicker`).
class ColorThemePicker extends StatelessWidget {
  const ColorThemePicker({super.key, required this.selected, required this.onSelect});

  final ColorTheme selected;
  final ValueChanged<ColorTheme> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FormLabel('Choose Color Theme'),
        SizedBox(
          height: 78,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final theme in colorThemes)
                Semantics(
                  button: true,
                  selected: theme.id == selected.id,
                  label: theme.name,
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: () => onSelect(theme),
                    child: SizedBox(
                      width: 68,
                      child: Column(
                        spacing: 6,
                        children: [
                          AnimatedContainer(
                            duration: ChummeMotion.state,
                            width: 44,
                            height: 44,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.id == selected.id
                                    ? c.textPrimary
                                    : ChummePalette.transparent,
                                width: 2,
                              ),
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(color: theme.color, shape: BoxShape.circle),
                              child: theme.id == selected.id
                                  ? const Icon(
                                      PhosphorIconsBold.check,
                                      size: 18,
                                      color: ChummePalette.white,
                                    )
                                  : null,
                            ),
                          ),
                          Text(
                            theme.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.labelSmall?.copyWith(
                              color: c.textMuted,
                              fontSize: ChummeType.caption,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "Choose Icon": a row of emoji, the picked one framed (RN `EmojiPicker`).
class CircleEmojiPicker extends StatelessWidget {
  const CircleEmojiPicker({super.key, required this.selected, required this.onSelect});

  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FormLabel('Choose Icon'),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final emoji in circleEmojis.toSet())
                Padding(
                  padding: const EdgeInsets.only(right: ChummeSpace.s2),
                  child: Semantics(
                    button: true,
                    selected: emoji == selected,
                    label: emoji,
                    child: InkWell(
                      onTap: () => onSelect(emoji),
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: ChummeMotion.state,
                        width: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: emoji == selected
                              ? c.brandPrimary.withValues(alpha: 0.18)
                              : c.surfaceCard,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: emoji == selected ? c.brandPrimary : c.borderSubtle,
                          ),
                        ),
                        child: Text(
                          emoji,
                          textScaler: TextScaler.noScaling,
                          style: const TextStyle(fontSize: ChummeType.title),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
