import 'package:flutter/widgets.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/studio_repository.dart';
import 'coach_marks.dart';

/// The three first-run tours. One flag each, so a listener who is approved as
/// a singer still sees the singer tour the first time it applies. RN
/// `TourKind` in `useLyricsTutorial.ts`.
enum KaraokeTour {
  listener,
  singer,
  host;

  static KaraokeTour forRole(StudioRole role) => switch (role) {
    StudioRole.listener => listener,
    StudioRole.singer => singer,
    StudioRole.producer => host,
  };

  /// The SharedPreferences key that marks the tour as seen. RN's AsyncStorage
  /// name for it.
  String get prefsKey => '@chumme/tutorial/lyrics-recording/v2/$name';
}

/// Settings › App Tutorial: forgets that the tours were seen, so the next
/// karaoke room shows the one for the user's role again. RN
/// `requestTutorial` in `app/settings.tsx`, which replays on the next visit
/// too, since the tour points at the room's own controls.
Future<void> replayKaraokeTours() async {
  final prefs = await SharedPreferences.getInstance();
  for (final tour in KaraokeTour.values) {
    await prefs.remove(tour.prefsKey);
  }
}

/// The controls the tours spotlight.
class KaraokeTourKeys {
  final headerArea = GlobalKey(debugLabel: 'tour-header');
  final liveBadge = GlobalKey(debugLabel: 'tour-live');
  final menuButton = GlobalKey(debugLabel: 'tour-menu');
  final statusStrip = GlobalKey(debugLabel: 'tour-strip');
  final lyricsStage = GlobalKey(debugLabel: 'tour-lyrics');

  /// Host and singer.
  final controlsArea = GlobalKey(debugLabel: 'tour-controls');

  /// Listener.
  final listenerArea = GlobalKey(debugLabel: 'tour-listener');
  final listenerQueue = GlobalKey(debugLabel: 'tour-listener-queue');
  final listenerRequest = GlobalKey(debugLabel: 'tour-listener-request');
}

/// The tips of [tour]. Each step's target is found when it is shown, so the
/// spotlight follows the real layout. RN `buildSteps`.
List<CoachStep> karaokeTourSteps(KaraokeTour tour, KaraokeTourKeys k) {
  switch (tour) {
    case KaraokeTour.listener:
      return [
        const CoachStep(
          key: 'welcome',
          icon: PhosphorIconsRegular.headphones,
          title: "You're listening in",
          body: 'You hear the song and see the lyrics live with everyone in the room. Here’s how to follow along and how to get the mic.',
        ),
        CoachStep(
          key: 'strip',
          icon: PhosphorIconsRegular.pulse,
          title: 'What’s happening now',
          body: 'This line tells you who is singing, when the next take starts, and if your connection drops.',
          target: k.statusStrip,
          radius: 999,
        ),
        CoachStep(
          key: 'lyrics',
          icon: PhosphorIconsRegular.musicNotes,
          title: 'Sing along in your head',
          body: 'The lyrics follow the host’s track. The host controls where the song is, so you never get out of sync.',
          target: k.lyricsStage,
        ),
        CoachStep(
          key: 'live',
          icon: PhosphorIconsRegular.users,
          title: 'See who’s here',
          body: 'Tap LIVE to see everyone in the room. The number is how many people are listening and singing.',
          target: k.liveBadge,
          radius: 999,
        ),
        CoachStep(
          key: 'queue',
          icon: PhosphorIconsRegular.list,
          title: 'What’s up next',
          body: 'Open the queue to see which songs are coming. Once you’re a singer you can add your own.',
          target: k.listenerQueue,
          radius: 999,
        ),
        CoachStep(
          key: 'request',
          icon: PhosphorIconsRegular.hand,
          title: 'Request to sing',
          body: 'Tap “Request to Sing” and the host gets your request. While you wait you can tap Cancel to take it back.',
          target: k.listenerRequest,
          radius: 999,
        ),
        CoachStep(
          key: 'approved',
          icon: PhosphorIconsRegular.microphone,
          title: 'When the host says yes',
          body: 'You become a singer. The host starts each take with a 3-2-1, your mic turns on by itself, and your take is sent to the host when it ends.',
          target: k.listenerRequest,
          radius: 999,
        ),
        CoachStep(
          key: 'share',
          icon: PhosphorIconsRegular.shareNetwork,
          title: 'Bring your friends',
          body: 'Use the ⋯ menu to share an invite link or the room code.',
          target: k.menuButton,
          radius: 999,
        ),
      ];
    case KaraokeTour.singer:
      return [
        const CoachStep(
          key: 'promoted',
          icon: PhosphorIconsRegular.star,
          title: 'You have the mic',
          body: 'The host made you a singer. Here’s what changes.',
        ),
        CoachStep(
          key: 'takes',
          icon: PhosphorIconsRegular.microphone,
          title: 'Takes start together',
          body: 'When the host starts a take you’ll see 3-2-1 and your mic turns on by itself. Sing along to the lyrics until the take ends.',
          target: k.controlsArea,
        ),
        CoachStep(
          key: 'stage',
          icon: PhosphorIconsRegular.caretDown,
          title: 'Just you and the lyrics',
          body: 'While you sing, the screen clears down to the lyrics. Tap “Show” at the top to bring the controls back.',
          target: k.headerArea,
        ),
        CoachStep(
          key: 'sent',
          icon: PhosphorIconsRegular.checks,
          title: 'Your take goes to the host',
          body: 'When a take ends it uploads by itself. This line says when it has been sent, or offers Retry if it didn’t make it.',
          target: k.statusStrip,
          radius: 999,
        ),
        CoachStep(
          key: 'queue',
          icon: PhosphorIconsRegular.list,
          title: 'Add songs to the queue',
          body: 'Use Queue to add the songs you want to sing next, and My Songs to find your recordings later.',
          target: k.controlsArea,
        ),
      ];
    case KaraokeTour.host:
      return [
        CoachStep(
          key: 'record',
          icon: PhosphorIconsRegular.microphone,
          title: 'Sing with the track',
          body: 'Tap the mic for a 3-2-1 countdown, then sing along to the lyrics. Tap it again to stop. You can cancel during the countdown.',
          target: k.controlsArea,
        ),
        CoachStep(
          key: 'stage',
          icon: PhosphorIconsRegular.caretDown,
          title: 'Just you and the lyrics',
          body: 'While you sing, the screen clears down to the lyrics. Tap “Show” at the top to bring the controls back.',
          target: k.headerArea,
        ),
        CoachStep(
          key: 'take-ready',
          icon: PhosphorIconsRegular.checkCircle,
          title: 'Keep the best take',
          body: 'When you stop, Retake, Preview and Save appear here. Save merges everyone’s takes into My Recordings.',
          target: k.controlsArea,
        ),
        CoachStep(
          key: 'requests',
          icon: PhosphorIconsRegular.hand,
          title: 'Listeners can ask to sing',
          body: 'Requests show up on this line. Tap View to approve or deny them.',
          target: k.statusStrip,
          radius: 999,
        ),
        CoachStep(
          key: 'share',
          icon: PhosphorIconsRegular.shareNetwork,
          title: 'Invite your friends',
          body: 'Share the room from the ⋯ menu so others can hop in and sing live.',
          target: k.menuButton,
          radius: 999,
        ),
      ];
  }
}
