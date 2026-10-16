import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';

/// The Collab tab. Port of RN `app/(tabs)/collaboration/index.tsx` +
/// `modules/chumme-ds/screens/CollabScreen.tsx` ("Spotlight" layout):
/// Crowdsinging as a full-width hero, Music Playlist and My Recordings under
/// "Your music".
///
/// The hero opens the Room Browser, as RN's `room-browser?collabMode=crowd`
/// does (crowd is the only mode). My Recordings isn't built yet.
class CollabScreen extends StatelessWidget {
  const CollabScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      body: ChummeAmbientBackground(
        drift: true,
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              ChummeSpace.s5,
              ChummeSpace.s6,
              ChummeSpace.s5,
              ChummeSpace.s6,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: ChummeSpace.s5),
                child: Row(
                  spacing: ChummeSpace.s2,
                  children: [
                    Flexible(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'Collaboration',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.displaySmall,
                        ),
                      ),
                    ),
                    ChummeSparkle(size: 18, color: c.biasGold),
                  ],
                ),
              ),
              _CrowdsingingHero(onPressed: () => context.push(Routes.collabRoomBrowser)),
              Padding(
                padding: const EdgeInsets.only(top: ChummeSpace.s6, bottom: ChummeSpace.s3),
                child: Semantics(
                  header: true,
                  child: Text(
                    'YOUR MUSIC',
                    style: t.labelMedium?.copyWith(
                      color: c.textMuted,
                      letterSpacing: ChummeType.trackingWide,
                    ),
                  ),
                ),
              ),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: ChummeSpace.s4,
                  children: [
                    Expanded(
                      child: ChummeFeatureCard(
                        icon: const ChummeIconTile(
                          size: 52,
                          icon: Icon(PhosphorIconsRegular.musicNote),
                        ),
                        title: 'Music Playlist',
                        subtitle: 'Browse songs',
                        onPressed: () => context.push(Routes.collabPlaylist),
                      ),
                    ),
                    Expanded(
                      child: ChummeFeatureCard(
                        icon: const ChummeIconTile(
                          size: 52,
                          icon: Icon(PhosphorIconsRegular.microphone),
                        ),
                        title: 'My Recordings',
                        subtitle: 'Your takes',
                        onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('My Recordings is coming soon.')),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CrowdsingingHero extends StatelessWidget {
  const _CrowdsingingHero({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: 'Crowdsinging. Find a room and sing together',
      excludeSemantics: true,
      child: ChummePressable(
        onPressed: onPressed,
        focusShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ChummeRadius.lg)),
        pressedScale: ChummeMotion.pressScaleSurface,
        child: Container(
          constraints: const BoxConstraints(minHeight: 236),
          padding: const EdgeInsets.all(ChummeSpace.s5),
          decoration: BoxDecoration(
            color: chumme.fills.brandBtn,
            borderRadius: BorderRadius.circular(ChummeRadius.lg),
            boxShadow: chumme.shadows.premiumGlow,
          ),
          // RN `justifyContent: space-between`: the pill row sits at the top,
          // the CTA at the bottom, and the title block floats between.
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: ChummeSpace.s4,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
                    decoration: BoxDecoration(
                      color: ChummePalette.black.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(ChummeRadius.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: ChummeSpace.s2,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: c.accentEmberSoft,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Text('LIVE ROOMS', style: t.labelSmall?.copyWith(color: c.textOnBrand)),
                      ],
                    ),
                  ),
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: ChummePalette.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(ChummeRadius.iconTile),
                    ),
                    child: Icon(PhosphorIconsRegular.users, size: 26, color: c.textOnBrand),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: ChummeSpace.s1,
                children: [
                  Text('Crowdsinging', style: t.displaySmall?.copyWith(color: c.textOnBrand)),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 280),
                    child: Text(
                      'Jump into a live room and sing the same song with fans everywhere.',
                      style: t.bodyLarge?.copyWith(
                        color: ChummePalette.white.withValues(alpha: 0.88),
                        height: 22 / 15,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s5),
                decoration: BoxDecoration(
                  color: c.textOnBrand,
                  borderRadius: BorderRadius.circular(ChummeRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: ChummeSpace.s2,
                  children: [
                    Text(
                      'Find a room',
                      style: t.labelLarge?.copyWith(color: chumme.fills.brandBtn),
                    ),
                    Icon(PhosphorIconsBold.arrowRight, size: 18, color: chumme.fills.brandBtn),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
