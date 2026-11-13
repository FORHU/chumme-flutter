import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/sheets.dart';
import '../../../ds/tokens.dart';

/// The full emoji picker behind "+" in a message's quick reactions: every
/// emoji by category, with search, skin tones and the ones used recently.
/// Returns the emoji picked, or null if the sheet was closed.
///
/// Emojis are drawn with the phone's own emoji font, so they look the same as
/// the ones from its keyboard. Ones the phone can't draw are left out.
Future<String?> showEmojiReactionPicker(BuildContext context) => showChummeSheet<String>(
  context,
  builder: (context) => const EmojiReactionPicker(),
);

class EmojiReactionPicker extends StatelessWidget {
  const EmojiReactionPicker({super.key});

  static const height = 340.0;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final background = Theme.of(context).bottomSheetTheme.backgroundColor ?? c.surfaceCard;
    return SizedBox(
      height: height,
      child: EmojiPicker(
        onEmojiSelected: (_, emoji) => Navigator.pop(context, emoji.emoji),
        config: Config(
          height: height,
          checkPlatformCompatibility: true,
          emojiViewConfig: EmojiViewConfig(
            columns: 8,
            emojiSizeMax: 30,
            backgroundColor: background,
            recentsLimit: 24,
            noRecents: Text(
              'Emojis you react with show up here',
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(color: c.textMuted),
            ),
          ),
          categoryViewConfig: CategoryViewConfig(
            backgroundColor: background,
            indicatorColor: c.brandPrimary,
            iconColor: c.textMuted,
            iconColorSelected: c.brandPrimary,
            backspaceColor: c.brandPrimary,
            dividerColor: c.borderSubtle,
          ),
          // No text field to delete from: only search.
          bottomActionBarConfig: BottomActionBarConfig(
            showBackspaceButton: false,
            backgroundColor: background,
            buttonColor: background,
            buttonIconColor: c.textSecondary,
          ),
          searchViewConfig: SearchViewConfig(
            backgroundColor: background,
            buttonIconColor: c.textSecondary,
            hintText: 'Search emoji',
            inputTextStyle: t.bodyMedium?.copyWith(color: c.textPrimary),
            hintTextStyle: t.bodyMedium?.copyWith(color: c.textMuted),
          ),
          skinToneConfig: SkinToneConfig(
            dialogBackgroundColor: c.surfaceCardHover,
            indicatorColor: c.textMuted,
          ),
        ),
      ),
    );
  }
}

/// The "+" at the end of the quick reactions.
class MoreReactionsButton extends StatelessWidget {
  const MoreReactionsButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Semantics(
      button: true,
      label: 'More reactions',
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.surfaceCardHover,
            border: Border.all(color: c.borderSubtle),
          ),
          child: Icon(PhosphorIconsRegular.plus, size: ChummeType.title, color: c.textSecondary),
        ),
      ),
    );
  }
}
