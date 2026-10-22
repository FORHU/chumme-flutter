import 'package:flutter/painting.dart';

/// `#RGB`, `#RRGGBB` or `#AARRGGBB` (the `#` optional, as ESPN sends it) →
/// colour; anything else → null.
Color? parseHexColor(String? hex) {
  if (hex == null) return null;
  var h = hex.trim().replaceFirst('#', '');
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  if (h.length == 6) h = 'FF$h';
  if (h.length != 8) return null;
  final value = int.tryParse(h, radix: 16);
  return value == null ? null : Color(value);
}

/// [color], lightened (same hue and saturation) until its relative luminance
/// reaches [minLuminance], so it reads on the app's near-black grounds. RN
/// `utils/color.ts` `readableOnDark`; 0.2 is ~4.5:1 against the background.
Color readableOnDark(Color color, {double minLuminance = 0.2}) {
  if (color.computeLuminance() >= minLuminance) return color;
  final hsl = HSLColor.fromColor(color);
  var lo = hsl.lightness;
  var hi = 1.0;
  for (var step = 0; step < 12; step++) {
    final mid = (lo + hi) / 2;
    if (hsl.withLightness(mid).toColor().computeLuminance() >= minLuminance) {
      hi = mid;
    } else {
      lo = mid;
    }
  }
  return hsl.withLightness(hi).toColor();
}
