import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';

/// The four intro slides a logged-out user sees first. Port of RN
/// `modules/auth/components/OnboardingScreen.tsx` (same copy and order).
///
/// Skip and Get Started both go to Login. Each slide plays its own muted,
/// looping background video from the CDN (the same URLs as RN's fallbacks); the
/// ambient background shows until the video is ready or if it can't load.
class OnboardingIntroScreen extends StatefulWidget {
  const OnboardingIntroScreen({super.key});

  @override
  State<OnboardingIntroScreen> createState() => _OnboardingIntroScreenState();
}

class _Slide {
  const _Slide(this.tag, this.headline, this.accentLine, this.body, this.cta, this.video);
  final String tag;
  final List<String> headline;
  final int accentLine;
  final String body;
  final String cta;
  final String video;
}

const _slides = [
  _Slide(
    'CONNECT',
    ['Connect through', 'Music'],
    1,
    'Share emotions and unforgettable moments in one unified timeline',
    'Continue',
    'https://d1r17mifoniiby.cloudfront.net/uploads/1777344383231-1b0c9350d6a1a85d.mp4',
  ),
  _Slide(
    'AI POWERED',
    ['AI-Powered', 'Features'],
    0,
    'Personalized recommendations, vocal coaching, and AI chat companions',
    'Continue',
    'https://d1r17mifoniiby.cloudfront.net/uploads/1777344540675-88001b84b1662c7e.mp4',
  ),
  _Slide(
    'COMMUNITY',
    ['Exclusive', 'Community'],
    0,
    'Join intimate communities around your favorite artists and genres',
    'Continue',
    'https://d1r17mifoniiby.cloudfront.net/uploads/1777344571375-190b7cdc0cc1c6d3.mp4',
  ),
  _Slide(
    'SING TOGETHER',
    ['Crowd', 'Singing'],
    0,
    'Collaborate line-by-line with fans worldwide on magical performances',
    'Get Started',
    'https://d1r17mifoniiby.cloudfront.net/uploads/1777344598233-939c889cf0d19fce.mp4',
  ),
];

/// Clear at the top, near-opaque under the copy: RN's onboarding gradient.
const _scrim = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [
    ChummePalette.scrim0,
    ChummePalette.scrim30,
    ChummePalette.scrim75,
    ChummePalette.scrim97,
    ChummePalette.scrim,
  ],
  stops: [0, 0.3, 0.55, 0.75, 1],
);

class _OnboardingIntroScreenState extends State<OnboardingIntroScreen> {
  final _pages = PageController();
  int _index = 0;

  bool get _isLast => _index == _slides.length - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_isLast) return context.go(Routes.login);
    _pages.nextPage(duration: ChummeMotion.state * 2, curve: ChummeMotion.stateCurve);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.chumme.colors;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: ChummeAmbientBackground(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ChummeBackgroundVideo(url: _slides[_index].video, scrim: _scrim),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  ChummeSpace.s6,
                  ChummeSpace.s4,
                  ChummeSpace.s6,
                  ChummeSpace.s6,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Progress: one bar per slide, filled up to the current one.
                    Row(
                      spacing: ChummeSpace.s2,
                      children: List.generate(
                        _slides.length,
                        (i) => Expanded(
                          child: AnimatedContainer(
                            duration: ChummeMotion.state,
                            height: 4,
                            decoration: BoxDecoration(
                              color: i <= _index
                                  ? colors.brandPrimary
                                  : ChummePalette.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(ChummeRadius.pill),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 48,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _isLast
                            ? null
                            : TextButton(
                                onPressed: () => context.go(Routes.login),
                                child: Text(
                                  'Skip',
                                  style: text.titleSmall?.copyWith(color: colors.textSecondary),
                                ),
                              ),
                      ),
                    ),
                    Expanded(
                      child: PageView.builder(
                        controller: _pages,
                        itemCount: _slides.length,
                        onPageChanged: (i) => setState(() => _index = i),
                        itemBuilder: (context, i) => _SlideView(slide: _slides[i]),
                      ),
                    ),
                    ChummeButton(
                      label: _isLast ? 'Get Started' : _slides[_index].cta,
                      size: ChummeButtonSize.lg,
                      onPressed: _next,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});

  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    final colors = context.chumme.colors;
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(slide.tag, style: text.labelSmall?.copyWith(color: colors.pink300, letterSpacing: 2)),
        const SizedBox(height: ChummeSpace.s3),
        for (var line = 0; line < slide.headline.length; line++)
          Text(
            slide.headline[line],
            style: text.displayLarge?.copyWith(
              color: line == slide.accentLine ? colors.pink300 : colors.textPrimary,
              height: 1.1,
            ),
          ),
        const SizedBox(height: ChummeSpace.s4),
        Text(slide.body, style: text.bodyLarge?.copyWith(color: colors.textSecondary)),
        const SizedBox(height: ChummeSpace.s8),
      ],
    );
  }
}
