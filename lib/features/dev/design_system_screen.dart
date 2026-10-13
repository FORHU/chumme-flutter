import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../ds/chumme_theme.dart';
import '../../ds/tokens.dart';
import '../../ds/widgets/widgets.dart';

/// Debug-only: every design-system widget in every state, with toggles, so
/// the components can be checked on a device before the screens that use them
/// are ported. Delete once those screens exist.
class DesignSystemScreen extends StatefulWidget {
  const DesignSystemScreen({super.key});

  @override
  State<DesignSystemScreen> createState() => _DesignSystemScreenState();
}

class _DesignSystemScreenState extends State<DesignSystemScreen> {
  bool _loading = false;
  bool _disabled = false;
  bool _live = true;
  bool _holo = false;
  bool _ring = true;
  bool _playing = true;
  bool _drift = false;
  bool _reduceMotion = false;

  bool _micOn = true;
  bool _fakeBusy = false;
  int _listeners = 128;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Moves the live badge's count so its label animation shows.
    _ticker = Timer.periodic(const Duration(seconds: 2), (_) {
      setState(() => _listeners += 1 + DateTime.now().second % 4);
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _tapped(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Tapped: $what'), duration: const Duration(milliseconds: 900)),
      );
  }

  Future<void> _fakeLoad() async {
    setState(() => _fakeBusy = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _fakeBusy = false);
  }

  /// `null` while the Disabled toggle is on, so every tappable greys out.
  VoidCallback? _on(String what) => _disabled ? null : () => _tapped(what);

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;

    return Scaffold(
      backgroundColor: c.bgApp,
      appBar: AppBar(
        title: const Text('Design system'),
        backgroundColor: c.bgApp,
        surfaceTintColor: Colors.transparent,
      ),
      // Overriding the media query lets "Reduce motion" act like the OS
      // setting for everything below it.
      body: MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: _reduceMotion),
        child: Column(
          children: [
            _Controls(
              toggles: [
                ('Loading', _loading, (v) => _loading = v),
                ('Disabled', _disabled, (v) => _disabled = v),
                ('Live', _live, (v) => _live = v),
                ('Holo', _holo, (v) => _holo = v),
                ('Ring', _ring, (v) => _ring = v),
                ('Playing', _playing, (v) => _playing = v),
                ('Drift', _drift, (v) => _drift = v),
                ('Reduce motion', _reduceMotion, (v) => _reduceMotion = v),
              ],
              onChanged: (apply, value) => setState(() => apply(value)),
            ),
            Expanded(
              child: ChummeAmbientBackground(
                drift: _drift,
                // One shared blur pass for every glass widget in the list.
                child: BackdropGroup(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      ChummeSpace.s5,
                      ChummeSpace.s4,
                      ChummeSpace.s5,
                      ChummeSpace.s9,
                    ),
                    children: [
                      ..._buttons(),
                      ..._iconButtons(),
                      ..._iconTiles(),
                      ..._avatars(),
                      ..._badges(),
                      ..._glass(),
                      ..._cards(),
                      ..._accents(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buttons() => [
    const _Section('ChummeButton', 'Variants × sizes. Toggle Loading / Disabled above.'),
    for (final size in ChummeButtonSize.values)
      _Row([
        for (final variant in ChummeButtonVariant.values)
          ChummeButton(
            label: variant.name,
            variant: variant,
            size: size,
            loading: _loading,
            onPressed: _on('${variant.name} ${size.name}'),
          ),
      ]),
    const SizedBox(height: ChummeSpace.s3),
    const _Note('Tap to see the spinner slide in for 2s:'),
    SizedBox(
      width: double.infinity,
      child: ChummeButton(
        label: _fakeBusy ? 'Logging in' : 'Log in',
        size: ChummeButtonSize.lg,
        loading: _fakeBusy,
        onPressed: _disabled ? null : _fakeLoad,
      ),
    ),
  ];

  List<Widget> _iconButtons() => [
    const _Section('ChummeIconButton', 'Ghost glass, brand fill. Tap the mic to swap its icon.'),
    _Row([
      ChummeIconButton(
        icon: const Icon(PhosphorIconsRegular.caretLeft),
        semanticLabel: 'Go back',
        onPressed: _on('back'),
      ),
      ChummeIconButton(
        icon: const Icon(PhosphorIconsRegular.dotsThree),
        semanticLabel: 'More options',
        onPressed: _on('more'),
      ),
      ChummeIconButton(
        icon: Icon(_micOn ? PhosphorIconsRegular.microphone : PhosphorIconsRegular.microphoneSlash),
        semanticLabel: _micOn ? 'Mute microphone' : 'Unmute microphone',
        onPressed: _disabled ? null : () => setState(() => _micOn = !_micOn),
      ),
      ChummeIconButton(
        icon: const Icon(PhosphorIconsRegular.userPlus),
        semanticLabel: 'Invite friends',
        tone: ChummeIconButtonTone.brand,
        onPressed: _on('invite'),
      ),
      ChummeIconButton(
        icon: const Icon(PhosphorIconsRegular.heart),
        semanticLabel: 'Like',
        tone: ChummeIconButtonTone.brand,
        size: 36,
        onPressed: _on('like (36)'),
      ),
    ]),
  ];

  List<Widget> _iconTiles() => [
    const _Section('ChummeIconTile', '40 / 52 / 64. Toggle Live for gradient + pulsing glow.'),
    _Row([
      ChummeIconTile(icon: const Icon(PhosphorIconsRegular.musicNote), size: 40, live: _live),
      ChummeIconTile(icon: const Icon(PhosphorIconsRegular.microphone), size: 52, live: _live),
      ChummeIconTile(icon: const Icon(PhosphorIconsRegular.users), live: _live),
      const ChummeIconTile(icon: Icon(PhosphorIconsRegular.star), size: 52),
    ]),
  ];

  List<Widget> _avatars() => [
    const _Section(
      'ChummeAvatar',
      'Sizes xs to xl. Photo fades in over initials; a broken link keeps the initials.',
    ),
    _Row([
      for (final size in [
        ChummeAvatarSize.xs,
        ChummeAvatarSize.sm,
        ChummeAvatarSize.md,
        ChummeAvatarSize.lg,
      ])
        ChummeAvatar(name: 'Kim Jiwoo', size: size, ring: _ring),
      ChummeAvatar(name: 'Lee Mina', size: ChummeAvatarSize.xl, ring: _ring),
    ]),
    _Row([
      ChummeAvatar(
        name: 'Photo',
        src: 'https://i.pravatar.cc/300?img=47',
        size: ChummeAvatarSize.lg,
        ring: _ring,
      ),
      ChummeAvatar(
        name: 'Broken Link',
        src: 'https://example.invalid/nope.jpg',
        size: ChummeAvatarSize.lg,
        ring: _ring,
      ),
      ChummeAvatar(
        name: 'Bias Ring',
        size: ChummeAvatarSize.lg,
        ring: _ring,
        biasColor: c.biasCyan,
      ),
    ]),
    _Row([
      ChummeAvatar(
        initials: 'JK',
        size: 110,
        frame: ChummeAvatarFrame.photocard,
        biasColor: c.biasViolet,
      ),
      const ChummeAvatar(
        name: 'Photo Card',
        src: 'https://i.pravatar.cc/400?img=32',
        size: 110,
        frame: ChummeAvatarFrame.photocard,
      ),
    ]),
  ];

  ChummeThemeColors get c => context.chumme.colors;

  List<Widget> _badges() => [
    const _Section('ChummeBadge', 'Live count changes every 2s to show the label animation.'),
    _Row([
      const ChummeBadge(label: 'New'),
      ChummeBadge(label: 'Live · $_listeners', tone: ChummeBadgeTone.live),
      const ChummeBadge(label: 'Draft', tone: ChummeBadgeTone.neutral),
      ChummeBadge(label: 'Bias: Jiwoo', tone: ChummeBadgeTone.bias, biasColor: c.biasViolet),
      ChummeBadge(label: 'Bias: Mina', tone: ChummeBadgeTone.bias, biasColor: c.biasCyan),
      const ChummeBadge(label: 'Top', icon: Icon(PhosphorIconsFill.star)),
    ]),
  ];

  List<Widget> _glass() => [
    const _Section('ChummeGlassSurface', 'Real blur over the background. Toggle Holo.'),
    ChummeGlassSurface(
      holo: _holo,
      padding: const EdgeInsets.all(ChummeSpace.s4),
      child: const _Note('Static surface: not tappable.'),
    ),
    const SizedBox(height: ChummeSpace.s3),
    ChummeGlassSurface(
      holo: _holo,
      onPressed: _on('glass surface'),
      padding: const EdgeInsets.all(ChummeSpace.s4),
      child: const _Note('Tappable surface: press it.'),
    ),
  ];

  List<Widget> _cards() => [
    const _Section('ChummeListCard', 'Tappable rows get a chevron that nudges on press.'),
    ChummeListCard(
      icon: ChummeIconTile(icon: const Icon(PhosphorIconsRegular.musicNote), size: 52, live: _live),
      title: 'Music Playlist',
      subtitle: 'Browse songs',
      holo: _holo,
      onPressed: _on('Music Playlist'),
    ),
    const SizedBox(height: ChummeSpace.s3),
    ChummeListCard(
      icon: const ChummeIconTile(icon: Icon(PhosphorIconsRegular.microphone), size: 52),
      title: 'My Recordings',
      subtitle: 'Your takes',
      trailing: ChummeWaveform(playing: _playing, height: 28),
      onPressed: _on('My Recordings'),
    ),
    const SizedBox(height: ChummeSpace.s3),
    const ChummeListCard(
      icon: ChummeIconTile(icon: Icon(PhosphorIconsRegular.users), size: 52),
      title: 'Static row',
      subtitle: 'No onPressed, so no chevron',
    ),
    const _Section('ChummeFeatureCard', 'Same height side by side; the icon lifts on press.'),
    IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ChummeFeatureCard(
              icon: ChummeIconTile(
                icon: const Icon(PhosphorIconsRegular.musicNote),
                size: 52,
                live: _live,
              ),
              title: 'Music Playlist',
              subtitle: 'Browse songs',
              holo: _holo,
              onPressed: _on('Music Playlist card'),
            ),
          ),
          const SizedBox(width: ChummeSpace.s3),
          Expanded(
            child: ChummeFeatureCard(
              icon: const ChummeIconTile(icon: Icon(PhosphorIconsRegular.microphone), size: 52),
              title: 'My Recordings',
              subtitle: 'Your takes',
              footer: ChummeWaveform(playing: _playing, height: 24),
              onPressed: _on('My Recordings card'),
            ),
          ),
        ],
      ),
    ),
  ];

  List<Widget> _accents() => [
    const _Section('ChummeSparkle', 'Twinkles every few seconds. Beside text, it sits centred.'),
    Row(
      spacing: ChummeSpace.s2,
      children: [
        Text('Collaboration', style: Theme.of(context).textTheme.headlineSmall),
        ChummeSparkle(size: 18, color: c.biasGold),
      ],
    ),
    _Row([
      const ChummeSparkle(),
      ChummeSparkle(size: 22, color: c.biasGold),
      ChummeSparkle(size: 28, color: c.biasCyan),
      const ChummeSparkle(size: 22, twinkle: false),
    ]),
    const _Section('ChummeWaveform', 'Active, inactive, and Playing (toggle above).'),
    _Row([
      ChummeWaveform(playing: _playing),
      ChummeWaveform(active: false, playing: _playing),
      ChummeWaveform(playing: _playing, color: c.biasCyan, height: 20, bars: 14),
    ]),
  ];
}

/// Pinned toggle chips above the list.
class _Controls extends StatelessWidget {
  const _Controls({required this.toggles, required this.onChanged});

  final List<(String, bool, void Function(bool))> toggles;
  final void Function(void Function(bool) apply, bool value) onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: c.bgCanvas,
        border: Border(bottom: BorderSide(color: c.borderSubtle)),
      ),
      // Wrapping, not a sideways scroll: every toggle stays in sight.
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4, vertical: ChummeSpace.s2),
        child: Wrap(
          spacing: ChummeSpace.s2,
          runSpacing: ChummeSpace.s2,
          children: [
            for (final (label, value, apply) in toggles)
              FilterChip(
                label: Text(label),
                selected: value,
                onSelected: (v) => onChanged(apply, v),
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
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodySmall!
        .copyWith(color: context.chumme.colors.textSecondary),
  );
}

/// Wrapping row, so a section never overflows a narrow phone.
class _Row extends StatelessWidget {
  const _Row(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
    child: Wrap(
      spacing: ChummeSpace.s3,
      runSpacing: ChummeSpace.s3,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    ),
  );
}
