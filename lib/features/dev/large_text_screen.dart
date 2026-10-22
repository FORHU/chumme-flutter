import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../ds/chumme_theme.dart';
import '../../ds/tokens.dart';
import '../../ds/widgets/widgets.dart';

/// Debug-only: the design-system widgets that hold text, at a chosen text
/// scale and phone width, to check large-text layouts on a device. Temporary;
/// delete once large text has been checked on the real screens.
class LargeTextScreen extends StatefulWidget {
  const LargeTextScreen({super.key});

  /// `null` keeps the device's own font size.
  static const scales = <(String, TextScaler?)>[
    ('System', null),
    ('100%', TextScaler.noScaling),
    ('150%', TextScaler.linear(1.5)),
    ('200%', TextScaler.linear(2)),
  ];

  /// A small phone, where large text runs out of room first.
  static const narrowWidth = 320.0;

  @override
  State<LargeTextScreen> createState() => _LargeTextScreenState();
}

class _LargeTextScreenState extends State<LargeTextScreen> {
  var _scale = 3;
  var _narrow = true;
  var _tab = 0;

  void _tapped(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Tapped: $what'), duration: const Duration(milliseconds: 900)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final media = MediaQuery.of(context);
    final scaler = LargeTextScreen.scales[_scale].$2 ?? media.textScaler;

    return Scaffold(
      backgroundColor: c.bgApp,
      appBar: AppBar(
        title: const Text('Large text'),
        backgroundColor: c.bgApp,
        surfaceTintColor: Colors.transparent,
      ),
      body: Column(
        children: [
          // Outside the override, so the controls stay a usable size.
          _Controls(
            scale: _scale,
            narrow: _narrow,
            onScale: (i) => setState(() => _scale = i),
            onNarrow: (v) => setState(() => _narrow = v),
          ),
          Expanded(
            child: Center(
              child: Container(
                constraints: BoxConstraints(
                  maxWidth: _narrow ? LargeTextScreen.narrowWidth : double.infinity,
                ),
                decoration: _narrow
                    ? BoxDecoration(
                        border: Border.symmetric(vertical: BorderSide(color: c.borderStrong)),
                      )
                    : null,
                child: MediaQuery(
                  data: media.copyWith(textScaler: scaler),
                  child: Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(
                            ChummeSpace.s4,
                            0,
                            ChummeSpace.s4,
                            ChummeSpace.s7,
                          ),
                          children: [
                            _Note(
                              'Body text at ${(scaler.scale(14) / 14 * 100).round()}%.'
                              // The device's own scaler isn't linear on Android 14+.
                              '${_scale == 0 ? ' Android 14+ scales large text less '
                                        'than small text.' : ''}',
                            ),
                            ..._lists(),
                            ..._cards(),
                            ..._badges(),
                            ..._buttons(),
                            ..._banners(),
                          ],
                        ),
                      ),
                      ChummeBottomNav(
                        currentIndex: _tab,
                        onSelected: (i) => setState(() => _tab = i),
                        items: const [
                          ChummeBottomNavItem(
                            icon: PhosphorIconsRegular.globe,
                            selectedIcon: PhosphorIconsFill.globe,
                            label: 'Circles',
                          ),
                          ChummeBottomNavItem(
                            icon: PhosphorIconsRegular.soccerBall,
                            selectedIcon: PhosphorIconsFill.soccerBall,
                            label: 'Sports',
                          ),
                          ChummeBottomNavItem(
                            icon: PhosphorIconsRegular.microphone,
                            selectedIcon: PhosphorIconsFill.microphone,
                            label: 'Collab',
                          ),
                          ChummeBottomNavItem(
                            icon: PhosphorIconsRegular.user,
                            selectedIcon: PhosphorIconsFill.user,
                            label: 'Profile',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _lists() => [
    const _Section('ChummeListGroup', 'A long value stops at 40% of the row; a short one hugs it.'),
    ChummeListGroup(
      children: [
        ChummeListRow(
          icon: PhosphorIconsRegular.globe,
          title: 'Language',
          value: 'English (United Kingdom)',
          onPressed: () => _tapped('Language'),
        ),
        ChummeListRow(
          icon: PhosphorIconsRegular.prohibit,
          title: 'Blocked accounts',
          value: '12',
          onPressed: () => _tapped('Blocked accounts'),
        ),
        ChummeListRow(
          icon: PhosphorIconsRegular.gear,
          title: 'Settings',
          onPressed: () => _tapped('Settings'),
        ),
      ],
    ),
    const _Section('ChummeListCard', 'Title and subtitle ellipsize.'),
    ChummeListCard(
      icon: const ChummeIconTile(icon: Icon(PhosphorIconsRegular.microphone)),
      title: 'My Recordings',
      subtitle: 'Every take you have saved',
      onPressed: () => _tapped('My Recordings'),
    ),
  ];

  List<Widget> _cards() => [
    const _Section('ChummeFeatureCard', 'Side by side, as on the Collab tab.'),
    IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ChummeFeatureCard(
              icon: const ChummeIconTile(icon: Icon(PhosphorIconsRegular.musicNote), size: 52),
              title: 'Music Playlist',
              subtitle: 'Browse songs',
              onPressed: () => _tapped('Music Playlist'),
            ),
          ),
          const SizedBox(width: ChummeSpace.s3),
          Expanded(
            child: ChummeFeatureCard(
              icon: const ChummeIconTile(icon: Icon(PhosphorIconsRegular.microphone), size: 52),
              title: 'My Recordings',
              subtitle: 'Your takes',
              onPressed: () => _tapped('My Recordings card'),
            ),
          ),
        ],
      ),
    ),
  ];

  List<Widget> _badges() => [
    const _Section('ChummeBadge', 'Every tone.'),
    Wrap(
      spacing: ChummeSpace.s2,
      runSpacing: ChummeSpace.s2,
      children: [
        for (final tone in ChummeBadgeTone.values)
          ChummeBadge(
            label: 'Bias: Kim Jiwoo',
            tone: tone,
            biasColor: context.chumme.colors.biasCyan,
          ),
      ],
    ),
  ];

  List<Widget> _buttons() => [
    const _Section('ChummeButton', 'Every size, with a long label.'),
    for (final size in ChummeButtonSize.values)
      Padding(
        padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
        child: ChummeButton(
          label: 'Join the listening party',
          size: size,
          onPressed: () => _tapped('${size.name} button'),
        ),
      ),
  ];

  List<Widget> _banners() => [
    const _Section('ChummeNetworkBanner', 'Offline and back online.'),
    const ChummeNetworkBanner(online: false),
    const SizedBox(height: ChummeSpace.s2),
    const ChummeNetworkBanner(online: true),
  ];
}

/// Pinned scale and width chips above the preview.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.scale,
    required this.narrow,
    required this.onScale,
    required this.onNarrow,
  });

  final int scale;
  final bool narrow;
  final ValueChanged<int> onScale;
  final ValueChanged<bool> onNarrow;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: c.bgCanvas,
        border: Border(bottom: BorderSide(color: c.borderSubtle)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4, vertical: ChummeSpace.s2),
        child: Wrap(
          spacing: ChummeSpace.s2,
          runSpacing: ChummeSpace.s2,
          children: [
            for (final (i, (label, _)) in LargeTextScreen.scales.indexed)
              ChoiceChip(
                label: Text(label),
                selected: i == scale,
                onSelected: (_) => onScale(i),
                selectedColor: c.borderBrand,
                side: BorderSide(color: c.borderStrong),
                visualDensity: VisualDensity.compact,
              ),
            FilterChip(
              label: Text('${LargeTextScreen.narrowWidth.round()}dp wide'),
              selected: narrow,
              onSelected: onNarrow,
              selectedColor: c.borderBrand,
              checkmarkColor: c.textPrimary,
              side: BorderSide(color: c.borderStrong),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.note);

  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: ChummeSpace.s7, bottom: ChummeSpace.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          _Note(note),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: ChummeSpace.s3),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall!
          .copyWith(color: context.chumme.colors.textSecondary),
    ),
  );
}
