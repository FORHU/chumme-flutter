import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/room_message.dart';
import '../data/translatable.dart';
import '../providers/message_translations.dart';

/// "Translate" under someone else's text message, and the translation once
/// tapped, in the language picked in the room header. Port of RN
/// `components/ui/MessageTranslation.tsx`.
///
/// Renders nothing for local (unsent) messages, which the server can't look
/// up, or for text with no real words in it. Callers mount it only on other
/// people's text messages.
class MessageTranslationView extends ConsumerWidget {
  const MessageTranslationView({super.key, required this.message});

  final RoomMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (message.isLocal || !hasTranslatableText(message.content)) return const SizedBox.shrink();

    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final id = message.id;
    final state = ref.watch(messageTranslationsProvider.select((m) => m[id]));
    final notifier = ref.read(messageTranslationsProvider.notifier);
    final meta = t.labelSmall?.copyWith(
      fontSize: ChummeType.caption,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: c.textMuted,
    );

    if (state case TranslationShown(:final result)) {
      final label = result.sameLanguage
          ? 'Already in ${result.sourceLanguage ?? 'your language'}'
          : 'Translated from ${result.sourceLanguage ?? 'another language'}';
      return Container(
        margin: const EdgeInsets.only(
          top: ChummeSpace.s1,
          left: ChummeSpace.s1,
          right: ChummeSpace.s1,
        ),
        padding: const EdgeInsets.only(left: ChummeSpace.s2),
        // A rule down the side ties it to the message without competing with
        // the bubble.
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: c.textPrimary.withValues(alpha: 0.14), width: 2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 3,
          children: [
            if (!result.sameLanguage && result.translation.isNotEmpty)
              SelectableText(
                result.translation,
                style: t.bodySmall?.copyWith(
                  fontSize: ChummeType.bodySm,
                  height: 18 / 13,
                  color: c.textSecondary,
                ),
              ),
            Wrap(
              spacing: ChummeSpace.s2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(label, style: meta),
                _Link(
                  label: 'Hide',
                  semanticLabel: 'Hide translation',
                  style: meta?.copyWith(fontWeight: FontWeight.w600, color: c.brandPrimary),
                  onTap: () => notifier.hide(id),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (state is TranslationLoading) {
      return Semantics(
        liveRegion: true,
        child: _Row(
          leading: SizedBox.square(
            dimension: 11,
            child: CircularProgressIndicator(strokeWidth: 1.5, color: c.textMuted),
          ),
          child: Text('Translating…', style: meta),
        ),
      );
    }

    final (label, semanticLabel, icon, onTap) = switch (state) {
      TranslationFailed(:final message) => (
        '$message · Retry',
        'Translation failed. $message. Retry',
        PhosphorIconsRegular.warningCircle,
        () => notifier.translate(id),
      ),
      TranslationHidden() => (
        'Show translation',
        null,
        PhosphorIconsRegular.translate,
        () => notifier.show(id),
      ),
      _ => ('Translate', null, PhosphorIconsRegular.translate, () => notifier.translate(id)),
    };
    return _Link(label: label, semanticLabel: semanticLabel, icon: icon, style: meta, onTap: onTap);
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.leading, required this.child});

  final Widget leading;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(ChummeSpace.s1),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: ChummeSpace.s1,
      children: [
        leading,
        Flexible(child: child),
      ],
    ),
  );
}

/// Small text button. The tap area reaches past the 11px text, like RN's
/// `hitSlop={8}`.
class _Link extends StatelessWidget {
  const _Link({
    required this.label,
    required this.onTap,
    this.style,
    this.icon,
    this.semanticLabel,
  });

  final String label;
  final String? semanticLabel;
  final IconData? icon;
  final TextStyle? style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, style: style);
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: icon == null
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s1),
                child: text,
              )
            : _Row(
                leading: Icon(icon, size: 13, color: style?.color),
                child: text,
              ),
      ),
    );
  }
}
