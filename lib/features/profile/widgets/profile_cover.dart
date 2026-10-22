import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../ds/tokens.dart';

/// The wide photo behind a profile header. A just-picked [file] wins over the
/// saved [url]; with neither, or when the image fails, a dark brand gradient
/// stands in, so the header never sits on a blank.
class ProfileCover extends StatelessWidget {
  const ProfileCover({super.key, this.url, this.file});

  final String? url;
  final File? file;

  /// Pink into the app's maroon, dark enough that white text and the
  /// status bar stay readable on it.
  static const fallback = DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [ChummePalette.pink750, ChummePalette.pink800, ChummePalette.maroon800],
        stops: [0, 0.45, 1],
      ),
    ),
    child: SizedBox.expand(),
  );

  @override
  Widget build(BuildContext context) {
    final file = this.file;
    final url = this.url;
    return LayoutBuilder(
      builder: (context, box) {
        // Decode at the width it's shown, not the photo's.
        final cacheWidth = box.maxWidth.isFinite
            ? (box.maxWidth * MediaQuery.devicePixelRatioOf(context)).round()
            : null;
        Widget fail(BuildContext _, Object _, StackTrace? _) => fallback;
        return switch ((file, url)) {
          (final File f, _) => Image.file(
            f,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: cacheWidth,
            errorBuilder: fail,
          ),
          (_, final String u) when u.isNotEmpty => Stack(
            fit: StackFit.expand,
            children: [
              // Under the photo while it loads, so it fades in over colour.
              fallback,
              Image(
                image: ResizeImage.resizeIfNeeded(cacheWidth, null, CachedNetworkImageProvider(u)),
                fit: BoxFit.cover,
                errorBuilder: fail,
                frameBuilder: (_, child, frame, sync) => AnimatedOpacity(
                  opacity: sync || frame != null ? 1 : 0,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : ChummeMotion.state,
                  child: child,
                ),
              ),
            ],
          ),
          _ => fallback,
        };
      },
    );
  }
}
