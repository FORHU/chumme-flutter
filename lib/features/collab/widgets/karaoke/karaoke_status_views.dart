import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';

/// A full-screen state shown instead of the recorder. It keeps a header with
/// Back, so the screen is never a dead end. RN `StatusShell`.
class _StatusShell extends StatelessWidget {
  const _StatusShell({required this.onBack, required this.children});

  final VoidCallback onBack;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Scaffold(
      backgroundColor: c.bgApp,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ChummeIconButton(
                    semanticLabel: 'Go back',
                    onPressed: onBack,
                    icon: const Icon(PhosphorIconsBold.caretLeft),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s7),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: ChummeSpace.s3,
                  children: children,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class KaraokeLoadingView extends StatelessWidget {
  const KaraokeLoadingView({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    Widget line(double factor, {double height = 18, double opacity = 1}) => FractionallySizedBox(
      widthFactor: factor,
      child: Opacity(
        opacity: opacity,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: c.surfaceCardHover,
            borderRadius: BorderRadius.circular(ChummeRadius.sm),
          ),
        ),
      ),
    );

    return _StatusShell(
      onBack: onBack,
      children: [
        Semantics(
          label: 'Loading song',
          liveRegion: true,
          child: ExcludeSemantics(
            child: Column(
              spacing: ChummeSpace.s4,
              children: [line(0.62, opacity: 0.4), line(0.84, height: 26), line(0.7, opacity: 0.4)],
            ),
          ),
        ),
        Text('Loading song…', style: t.bodyLarge?.copyWith(color: c.textSecondary)),
      ],
    );
  }
}

class KaraokeErrorView extends StatelessWidget {
  const KaraokeErrorView({
    super.key,
    required this.error,
    required this.onBack,
    required this.onRetry,
  });

  final String? error;
  final VoidCallback onBack;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return _StatusShell(
      onBack: onBack,
      children: [
        Icon(PhosphorIconsRegular.cloudWarning, size: 56, color: c.textSecondary),
        Semantics(
          header: true,
          child: Text("Couldn't load this song", textAlign: TextAlign.center, style: t.titleLarge),
        ),
        Text(
          error == null || error!.isEmpty ? 'Song not found' : error!,
          textAlign: TextAlign.center,
          style: t.bodyLarge?.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: ChummeSpace.s1),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: ChummeSpace.s3,
          runSpacing: ChummeSpace.s3,
          children: [
            ChummeButton(label: 'Retry', onPressed: onRetry),
            ChummeButton(label: 'Back', variant: ChummeButtonVariant.secondary, onPressed: onBack),
          ],
        ),
      ],
    );
  }
}

/// A song with no lyric lines at all. The host with something queued can skip
/// to it. RN `NoLyricsView`.
class KaraokeNoLyricsView extends StatelessWidget {
  const KaraokeNoLyricsView({super.key, required this.onBack, this.onNextInQueue});

  final VoidCallback onBack;
  final VoidCallback? onNextInQueue;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return _StatusShell(
      onBack: onBack,
      children: [
        Icon(PhosphorIconsRegular.musicNoteSimple, size: 56, color: c.textSecondary),
        Semantics(
          header: true,
          child: Text('No lyrics for this song', textAlign: TextAlign.center, style: t.titleLarge),
        ),
        Text(
          'The lyrics for this track aren’t available yet.',
          textAlign: TextAlign.center,
          style: t.bodyLarge?.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: ChummeSpace.s1),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: ChummeSpace.s3,
          runSpacing: ChummeSpace.s3,
          children: [
            if (onNextInQueue != null)
              ChummeButton(label: 'Next in queue', onPressed: onNextInQueue),
            ChummeButton(label: 'Back', variant: ChummeButtonVariant.secondary, onPressed: onBack),
          ],
        ),
      ],
    );
  }
}

/// The room's key was wrong. RN `InvalidKeyModal`.
Future<void> showInvalidKeyDialog(BuildContext context) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (dialogContext) {
    final c = dialogContext.chumme.colors;
    final t = Theme.of(dialogContext).textTheme;
    return Dialog(
      backgroundColor: c.surfaceCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: ChummePalette.coral500,
              ),
              child: Icon(PhosphorIconsFill.lockKey, size: 28, color: c.textPrimary),
            ),
            const SizedBox(height: ChummeSpace.s4),
            Semantics(
              header: true,
              child: Text(
                'Invalid Room Key',
                textAlign: TextAlign.center,
                style: t.titleLarge?.copyWith(fontSize: 18),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'The studio key you entered is incorrect. Please check your invite code and try again.',
              textAlign: TextAlign.center,
              style: t.bodyMedium?.copyWith(color: c.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 20),
            ChummeButton(
              label: 'Go Back',
              semanticLabel: 'Go back',
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        ),
      ),
    );
  },
);
