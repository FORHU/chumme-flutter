import 'package:flutter/foundation.dart';

/// Credits for bundled third-party art that isn't a Dart package with its
/// own LICENSE file. Shown by Flutter's license page (`showLicensePage`).
///
/// Noto animated emoji (the `animated_emoji` package's Lottie files, used for
/// chat reactions) are CC BY 4.0, which requires this attribution.
void registerThirdPartyLicenses() {
  LicenseRegistry.addLicense(
    () => Stream.value(
      const LicenseEntryWithLineBreaks(
        ['Noto Emoji Animation'],
        'Animated emoji from Noto Emoji Animation by Google, '
        'https://googlefonts.github.io/noto-emoji-animation/\n\n'
        'Licensed under the Creative Commons Attribution 4.0 International '
        'License (CC BY 4.0), https://creativecommons.org/licenses/by/4.0/',
      ),
    ),
  );
}
