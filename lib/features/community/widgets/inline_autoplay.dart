import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/inline_video.dart';
import 'viewport_visibility.dart';

/// Autoplay for a linked video (YouTube, TikTok, Facebook), by the same rule as
/// uploaded ones: the one video most in view plays, and stops once it's
/// scrolled away (see [videoAutoplayProvider]).
///
/// Waits [settleDelay] before starting, so flinging past a card doesn't load a
/// player for it. Also lets go of a video someone started by hand once it's out
/// of sight; otherwise nothing after it would autoplay.
class InlineAutoplay extends ConsumerStatefulWidget {
  const InlineAutoplay({
    super.key,
    required this.messageId,
    required this.builder,
    this.enabled = true,
  });

  static const settleDelay = Duration(milliseconds: 350);

  final String messageId;

  /// False while there's nothing to play: a photo, or a link still expanding.
  final bool enabled;

  /// `hold` keeps the video from starting by itself again until it has been
  /// scrolled away and back: for one that ended or was closed.
  final Widget Function(
    BuildContext context, {
    required bool autoplaying,
    required VoidCallback hold,
  })
  builder;

  @override
  ConsumerState<InlineAutoplay> createState() => _InlineAutoplayState();
}

/// Below this much on screen a video is out of sight.
const _goneFraction = 0.1;

class _InlineAutoplayState extends ConsumerState<InlineAutoplay> {
  /// Read in [initState], not on first use: that can be [dispose], where `ref`
  /// throws, and a throw there breaks every other card removed that frame.
  late final VideoAutoplay _autoplay;
  late final InlineVideo _inline;

  double _fraction = 0;
  bool _shown = true;
  bool _held = false;
  bool _settled = false;
  Timer? _settle;

  @override
  void initState() {
    super.initState();
    _autoplay = ref.read(videoAutoplayProvider.notifier);
    _inline = ref.read(inlineVideoProvider.notifier);
    ref.listenManual(videoAutoplayProvider, (_, chosen) => _onChosen(chosen == widget.messageId));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Off in a tab that isn't showing, and under a page opened over this one.
    final shown = TickerMode.valuesOf(context).enabled;
    if (shown == _shown) return;
    _shown = shown;
    _reportAfterFrame();
  }

  @override
  void didUpdateWidget(InlineAutoplay old) {
    super.didUpdateWidget(old);
    if (old.enabled != widget.enabled) _reportAfterFrame();
  }

  @override
  void dispose() {
    _settle?.cancel();
    // Not during the tree's teardown: providers can't change mid-build.
    Future.microtask(() {
      try {
        _autoplay.report(widget.messageId, 0, source: this);
        _inline.stop(widget.messageId);
      } catch (_) {
        // The room went away with this card.
      }
    });
    super.dispose();
  }

  void _onChosen(bool chosen) {
    if (!chosen) {
      _settle?.cancel();
      _settle = null;
      if (_settled) setState(() => _settled = false);
    } else if (!_settled && _settle == null) {
      _settle = Timer(InlineAutoplay.settleDelay, () {
        _settle = null;
        if (mounted) setState(() => _settled = true);
      });
    }
  }

  void _reportAfterFrame() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _report();
  });

  void _report() =>
      _autoplay.report(widget.messageId, widget.enabled && _shown ? _fraction : 0, source: this);

  void _onVisibility(double fraction) {
    _fraction = fraction;
    if (_held && fraction < autoplayVisibleFraction) setState(() => _held = false);
    if (fraction < _goneFraction) _inline.stop(widget.messageId);
    _report();
  }

  void _hold() {
    if (mounted && !_held) setState(() => _held = true);
  }

  @override
  Widget build(BuildContext context) {
    // A video someone started by hand comes first.
    final free = ref.watch(
      inlineVideoProvider.select((id) => id == null || id == widget.messageId),
    );
    final autoplaying =
        _settled &&
        _shown &&
        !_held &&
        free &&
        widget.enabled &&
        // Reduce-motion users get still videos.
        !MediaQuery.disableAnimationsOf(context);
    return ViewportVisibility(
      onChanged: _onVisibility,
      child: widget.builder(context, autoplaying: autoplaying, hold: _hold),
    );
  }
}

/// Tells a web player when the app leaves the screen and comes back. A WebView
/// goes on playing in the background, and no frame is drawn there for a rebuild
/// to stop it.
mixin PausesInBackground<T extends StatefulWidget> on State<T> {
  late final AppLifecycleListener _lifecycle;

  void onBackground();
  void onForeground();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: onBackground, onShow: onForeground);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }
}
