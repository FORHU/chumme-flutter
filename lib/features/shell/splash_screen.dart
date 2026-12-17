import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ds/widgets/chummee_logo_intro.dart';

/// True once the startup logo intro has played. The router keeps the app on
/// the splash until this and the stored session are both ready.
final splashIntroDoneProvider = NotifierProvider<SplashIntroDone, bool>(SplashIntroDone.new);

class SplashIntroDone extends Notifier<bool> {
  @override
  bool build() => false;

  void finish() => state = true;
}

/// Plays the logo intro while the stored session is being read at startup.
/// If the session takes longer, the intro holds on the finished logo.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: ChummeeLogoIntro(
          onFinished: () => ref.read(splashIntroDoneProvider.notifier).finish(),
        ),
      ),
    );
  }
}
