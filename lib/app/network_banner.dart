import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/connectivity.dart';
import '../ds/tokens.dart';
import '../ds/widgets/widgets.dart';

enum _Phase { hidden, offline, backOnline }

/// Shows [ChummeNetworkBanner] above the whole app while the device has no
/// network, then "Back online" for a moment once it returns. Goes in
/// `MaterialApp.builder`, around the navigator, so every route, sheet and
/// dialog sits below it.
///
/// The banner pushes the app down rather than covering it: it takes the
/// status bar's space, and [child] is told the status bar is that much
/// shorter, so screens' own `SafeArea`s don't pad twice.
class NetworkBanner extends ConsumerStatefulWidget {
  const NetworkBanner({super.key, required this.child});

  final Widget child;

  /// How long the network has to stay gone before the banner shows. Switching
  /// between Wi-Fi and mobile data often reports "no network" for a moment.
  static const offlineDelay = Duration(milliseconds: 1500);

  /// How long "Back online" stays up.
  static const backOnlineFor = Duration(seconds: 2);

  static const slide = Duration(milliseconds: 250);

  @override
  ConsumerState<NetworkBanner> createState() => _NetworkBannerState();
}

class _NetworkBannerState extends ConsumerState<NetworkBanner> with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: NetworkBanner.slide,
  );
  late final Animation<double> _shown = CurvedAnimation(
    parent: _slide,
    curve: ChummeMotion.stateCurve,
  );
  var _phase = _Phase.hidden;
  Timer? _offlineTimer;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    // Loading counts as online, so nothing flashes on launch.
    ref.listenManual(
      isOnlineProvider,
      (_, next) => _onNetwork(next.value ?? true),
      fireImmediately: true,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _slide.duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : NetworkBanner.slide;
  }

  @override
  void dispose() {
    _offlineTimer?.cancel();
    _hideTimer?.cancel();
    _slide.dispose();
    super.dispose();
  }

  void _onNetwork(bool online) {
    if (online) {
      _offlineTimer?.cancel();
      _offlineTimer = null;
      // A drop shorter than [offlineDelay] never showed, so nothing to undo.
      if (_phase == _Phase.offline) _show(_Phase.backOnline);
    } else if (_phase == _Phase.backOnline) {
      // Already on screen, so no reason to wait.
      _show(_Phase.offline);
    } else if (_phase == _Phase.hidden) {
      _offlineTimer ??= Timer(NetworkBanner.offlineDelay, () => _show(_Phase.offline));
    }
  }

  void _show(_Phase phase) {
    _offlineTimer = null;
    _hideTimer?.cancel();
    _hideTimer = phase == _Phase.backOnline ? Timer(NetworkBanner.backOnlineFor, _hide) : null;
    setState(() => _phase = phase);
    _slide.forward();
    final label = phase == _Phase.offline
        ? ChummeNetworkBanner.offlineLabel
        : ChummeNetworkBanner.onlineLabel;
    unawaited(
      SemanticsService.sendAnnouncement(View.of(context), label, Directionality.of(context)),
    );
  }

  void _hide() {
    _hideTimer = null;
    // "Back online" stays on the strip while it slides away. Going offline
    // meanwhile turns the slide around, and the phase stays.
    _slide.reverse().whenCompleteOrCancel(() {
      if (mounted && _slide.isDismissed) setState(() => _phase = _Phase.hidden);
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The same Column at every phase: [widget.child] must keep its element,
    // or the navigator and every screen's state would be rebuilt.
    return AnimatedBuilder(
      animation: _shown,
      builder: (context, child) {
        final t = _phase == _Phase.hidden ? 0.0 : _shown.value;
        // The banner grows to statusBar + its own height while [child]'s
        // status bar shrinks to 0, so the app slides down without a jump.
        final childTop = media.padding.top * (1 - t);
        return Column(
          children: [
            if (t > 0)
              AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle.light,
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    heightFactor: t,
                    child: ChummeNetworkBanner(online: _phase == _Phase.backOnline),
                  ),
                ),
              )
            else
              const SizedBox.shrink(),
            Expanded(
              child: MediaQuery(
                data: media.copyWith(
                  padding: media.padding.copyWith(top: childTop),
                  viewPadding: media.viewPadding.copyWith(
                    top: (media.viewPadding.top - media.padding.top * t).clamp(0, double.infinity),
                  ),
                ),
                child: child!,
              ),
            ),
          ],
        );
      },
      child: widget.child,
    );
  }
}
