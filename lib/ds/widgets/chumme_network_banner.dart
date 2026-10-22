import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../chumme_theme.dart';
import '../tokens.dart';

/// Full-width strip saying the device lost or got back its network. Not in RN,
/// which only says so in the chat input.
///
/// Meant for the top edge of the screen: it fills in behind the status bar
/// (the top of [MediaQuery.paddingOf]) and puts its text below it. Switching
/// [online] cross-fades the colour, icon and text.
class ChummeNetworkBanner extends StatelessWidget {
  const ChummeNetworkBanner({super.key, required this.online});

  /// False: "No internet connection". True: "Back online".
  final bool online;

  static const offlineLabel = 'No internet connection';
  static const onlineLabel = 'Back online';

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : ChummeMotion.state;
    // White on mint700 is 5:1; on surfaceCardPressed well past 7:1.
    final background = online ? ChummePalette.mint700 : c.surfaceCardPressed;
    final label = online ? onlineLabel : offlineLabel;

    return Material(
      type: MaterialType.transparency,
      child: AnimatedContainer(
        duration: duration,
        curve: ChummeMotion.stateCurve,
        width: double.infinity,
        decoration: BoxDecoration(
          color: background,
          border: Border(bottom: BorderSide(color: c.hairlineLight)),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: ChummeSpace.s1 + 2,
              horizontal: ChummeSpace.s4,
            ),
            child: AnimatedSwitcher(
              duration: duration,
              switchInCurve: ChummeMotion.stateCurve,
              switchOutCurve: ChummeMotion.stateCurve,
              child: Row(
                key: ValueKey(online),
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    online ? PhosphorIconsBold.wifiHigh : PhosphorIconsBold.wifiSlash,
                    size: ChummeType.bodySm + 1,
                    color: online ? c.textPrimary : ChummePalette.coral400,
                  ),
                  const SizedBox(width: ChummeSpace.s2),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: c.textPrimary,
                        fontWeight: ChummeType.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
