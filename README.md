# Chumme — Flutter app

The Flutter rewrite of the Expo / React Native app
([FORHU/chumme-app-v3](https://github.com/FORHU/chumme-app-v3)). The backend
(`chumme-api`) doesn't change; this app calls the same REST endpoints and
socket.io events.

Screens hidden in the RN app (the Discover feed, create post, trending, rising
stars, AI chat) are **not** migrated.

Clone the RN repo next to this one. You'll be porting screens from it all the
time, and paths in these docs like `chumme-app-v3/app/...` refer to it.



## Setup

1. **Flutter SDK** (stable, 3.47+). Add `<flutter>\bin` to your PATH, then run
   `flutter doctor`. Android toolchain must be ✓. Run
   `flutter doctor --android-licenses` if it asks.
2. **Env file**

   ```sh
   cp env/dev.example.json env/dev.json   # then fill SENTRY_DSN (same as RN .env)
   ```

   `env/*.json` is git-ignored. Values are baked in at build time. After
   editing, stop and run again; hot reload won't pick them up.
3. **Run**

   ```sh
   flutter pub get
   flutter run --dart-define-from-file=env/dev.json
   ```

   In VS Code, open this repo's root folder and use the **chumme (dev)**
   launch config, which already passes the env file.

The app installs as **Chumme Dev** (`com.chumme.app.dev`), next to the real
RN app, not over it.

### Check that the core works

Log in with a dev account, open the Profile tab, and tap **API check** under
Developer (debug builds only). It calls `GET /api/v1/users/me` with your token and opens a socket.io
connection. Both should say OK.

---

## Folder structure

```
lib/
  main.dart            entry: env check, Sentry, ProviderScope
  app/
    env.dart           build-time config (API_BASE_URL, CDN_URL, SENTRY_DSN, APP_ENV, …)
    router.dart        all routes + the auth guard + bottom tabs
    app.dart           MaterialApp.router
  core/                shared plumbing; features use it, never the other way round
    api/               Dio client, ApiException, JSON helpers
    auth/              AppUser, AuthApi (login / me / logout), AuthSession (state)
    storage/           secure token storage, storage keys
    socket/            socket.io client
    network/           isOnlineProvider (connectivity, for wording only)
    voice/             ElevenLabs speech through the API (TTS, realtime Scribe tokens)
    logging/           Log.debug / info / warn / error
  ds/                  design system: tokens, effects, theme (port of RN modules/chumme-ds)
  features/
    <feature>/
      data/            repository + models (API calls live here, nowhere else)
      providers/       Riverpod providers for the feature
      screens/         one file per route
      widgets/         widgets used only by this feature
test/                  mirrors lib/
```

---

## How to build a screen

Work from the RN screen and port it, don't redesign it. Example: the Circles
tab's category list (`/community`).

**1. Find the RN code.** Route file: `chumme-app-v3/app/(tabs)/community/index.tsx`.
If it's a 2-line re-export, open the module it points to. Note the API calls
(follow the hooks into `services/api/*.service.ts`; here
`community.service.ts`) and every state: loading, empty, error, pull to
refresh, pagination.

**2. Repository** (`features/community/data/community_repository.dart`)

```dart
final communityRepositoryProvider =
    Provider((ref) => CommunityRepository(ref.watch(dioProvider)));

class CommunityRepository {
  CommunityRepository(this._dio);
  final Dio _dio;

  Future<List<RoomCategory>> categories() async {
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/chumme-categories'));
    // RN reads `{ categories: [...] }`; unwrapList handles `{ data: [...] }` and bare lists.
    final body = unwrapData(res.data);
    final list = body is Map ? body['categories'] : body;
    return unwrapList(list).map(RoomCategory.fromJson).toList();
  }
}
```

- Always use `dioProvider`; it adds the token and handles 401 → refresh.
- Wrap calls in `guardApi(...)` so errors come out as `ApiException` with a
  readable `message`.
- Bodies come back bare or as `{ data: ... }`: use `unwrapObject` /
  `unwrapList`.
- Models: a plain class with `fromJson`. Read fields defensively
  (`as String? ?? ''`); the API isn't always consistent, and the RN types show
  which fields can be missing.

**3. Provider** (`features/community/providers/categories_provider.dart`)

```dart
final categoriesProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(communityRepositoryProvider).categories(),
);
```

For paginated lists or user actions, use a `Notifier` / `AsyncNotifier`.

**4. Screen**

```dart
final categories = ref.watch(categoriesProvider);
return categories.when(
  loading: () => const Center(child: CircularProgressIndicator()),
  error: (e, _) => ErrorState(message: e is ApiException ? e.message : '$e',
                              onRetry: () => ref.invalidate(categoriesProvider)),
  data: (items) => items.isEmpty ? const EmptyState(...) : ListView(...),
);
```

Use the design-system widgets from `lib/ds/` where one exists; plain Material
widgets are fine until it does.

**5. Route.** Add the path to `Routes` in `app/router.dart`, then add the
`GoRoute`. A detail page that opens inside a tab goes in that tab's `routes:`,
so the tab bar stays visible. Navigate with `context.push(...)` /
`context.go(...)`.

**6. Tracker.** Set the task to Done in the team's task tracker (ask the lead
for the link).

### Realtime

- **Socket:** `await ref.read(socketServiceProvider).ensureSocket()`, then
  register listeners right away and (re)join rooms in `socket.onConnect`, so
  rejoining after a network drop just works. Remove your listeners with
  `socket.off(event, handler)` in `dispose`. Event names are in the RN
  `services/socket/client.ts` and the module hooks
  (e.g. `modules/community/hooks/useCommunitySocket.ts`).
- **Room pattern:** `features/community/data/community_socket.dart` is the
  reference port. `CommunityRoomSocket` registers every listener before
  `join_room`, joins on every `connect`, and on detach emits `leave_room`
  and removes only its own handlers. It talks to a small `RoomSocket`
  interface, so tests drive it with a fake (`test/features/community/`).
  Copy it for other rooms (sports match rooms, collab).

### Session

- Current user: `ref.watch(currentUserProvider)`
- Log out: `ref.read(authSessionProvider.notifier).signOut()`
- After login / SSO / signup: `ref.read(authSessionProvider.notifier).signIn(tokens)`.
  The router moves to the Circles tab (`homeRoute`) by itself.
- New public (logged-out) routes must be added to `_publicRoutes` in
  `router.dart`, or the guard sends them back to login.

---

## Every day before you stop

```sh
dart format lib test
flutter analyze        # must say "No issues found!"
flutter test
flutter build apk --debug --dart-define-from-file=env/dev.json
```

Before any **release** build, check its config holds no key that mustn't ship
in the app (`ELEVENLABS_API_KEY`: the app no longer reads it, and this keeps it
from coming back); CI runs the same check:

```sh
dart run tool/check_release_env.dart env/prod.json
```

The on-device test (`integration_test/app_flow_test.dart`: sign in, send a
message in a Circle's room, open Collab, log out) runs against dev on an
emulator. Copy `env/integration.example.json` to `env/integration.json`, fill
in a test account and a Circle and room it can post in, then:

```sh
flutter test integration_test --dart-define-from-file=env/integration.json
```

If you changed how a design-system widget looks, `flutter test` fails on its
golden image. Regenerate with `flutter test --update-goldens test/ds/golden`,
open the changed PNGs in `test/ds/golden/goldens/` to check them, and commit
them with the change.

Then update your tasks in the tracker and test on a **real Android phone**, not
only the emulator.

---

## Decisions and known issues

| Topic | Decision / status |
|---|---|
| API host | `https://dev.mychumme.com` (same as RN `.env`). The old APK still dials `13.229.18.12:3002`; don't use that. |
| `minSdk` | **26** (Android 8.0). `sentry_flutter` 10 requires it. RN (Expo) supports 24. |
| Icons | `phosphor_flutter` (in the plan) is unmaintained and **doesn't compile** on Flutter 3.47, so the app uses `phosphoricons_flutter`, the same Phosphor set. |
| Offline banner | Not in RN, which only says so in the chat input. `NetworkBanner` (`app/network_banner.dart`, in `MaterialApp.builder`) shows "No internet connection" above every screen once the device has had no network for 1.5s (Wi-Fi ↔ mobile data handovers report none for a moment), then "Back online" for 2s when it returns. It pushes the app down into the status bar's space rather than covering it. It reads `isOnlineProvider` (`core/network/connectivity.dart`), which, like RN's NetInfo, counts a network as online only once `https://clients3.google.com/generate_204` answers 204, so Wi-Fi without internet (a captive portal) is offline. It probes on every network change, then every 60s while reachable and every 5s while not. No network (`connectivity_plus`) is offline at once, without a probe. |
| Token storage | Secure storage (keystore). RN uses plain AsyncStorage. |
| Refresh token | RN only stores the new access token after a refresh; Flutter also stores a new refresh token if the API sends one. |
| Login screen | `features/auth/screens/login_screen.dart` is a minimal working version for testing the core. Rebuild it on Day 4; keep the logic. |
| Google Sign-In | Built: `google_sign_in` 7 (`core/auth/google_sign_in_service.dart`) + the button on the login screen, which sends the Google **ID token** to `POST /auth/google-sso`. OAuth clients live in GCP project `chumme-e9468` (not 977080669111). `serverClientId` = `GOOGLE_WEB_CLIENT_ID` (web client "Chumme Sign In", the one the API accepts); empty hides the button. Android client "Chumme Flutter Dev Mark" registers `com.chumme.app.dev` + SHA-1 `B7:E6:72:C0:…:8A:F2`. Debug (and, for now, release) builds are signed with the shared `android/app/debug.keystore` in the repo, so every machine's build has that SHA-1 and no per-developer client is needed. After switching from a machine-signed build, uninstall the old app once (different signature). A build signed with any other key fails with `[16] Account reauth failed` / `DEVELOPER_ERROR` (the app treats a closed picker as a cancel; check the `[google]` debug log). No iOS client ID is configured. Sign-up screen has no Google button yet. |
| Socket.io | Server is socket.io 4.x (EIO 4); `socket_io_client` 3.x matches. **Websocket transport only**: the Dart client can't long-poll on mobile, so RN's `['polling', 'websocket']` never connects (20s `timeout` on every attempt). |
| Pinned messages | **In-memory mock**, same as RN: there's no pin API yet. Pins survive leaving a Circle, not an app restart, and only you see them. Swap `features/community/providers/pinned_messages.dart` when the endpoint lands. |
| Profile tab | Rows: Liked Songs, My Recordings, Collabs, My Circles, and your playlists with New playlist. The menu: Edit profile, View public profile, Settings, Blocked accounts, Log out (plus the dev tools in debug). Edit profile (photo, name, username) opens from its button or a tap on the photo; the photo goes up through `core/files/file_upload_repository.dart` (category `images`) and `PATCH /users/me` gets its file id as `avatar`. Bio, Instagram and YouTube aren't ported: RN kept them in screen state only. Not ported yet: the first-visit coach marks and the search over rows and playlists. The level/XP card uses RN's fixed placeholder tally (14 takes, 40 chants, 7 events) until the API can count them; swap `userLevelProvider`. The card says the numbers are a sample. |
| Blocked accounts | Server-owned (`GET /users/me/blocks`), held in memory for the session (`blockedUsersProvider`) and refetched when the screen opens. Not cached on disk like RN, so it's empty offline until the first load. |
| Settings | Profile tab › Settings: Security & Login, Notifications, Privacy (with Download my data, a JSON file of your account, settings and liked songs through the share sheet), App Tutorial (replays the karaoke tours in the next room), Terms of Service, Privacy Policy. Privacy and notification choices are **saved on the device only** (as in RN and as the Privacy Policy states); nothing enforces them server-side yet. Dropped from RN because they did nothing: Help Center, Rate Chumme, Discovery preferences, Ad personalization, and the shopping notification categories. |
| Legal text | `lib/features/settings/legal/legal_text.dart` is generated. To update it after the website changes, run `python tool/generate_legal.py` (needs `chumme-app-v3`, fetched, and `chumme-website` cloned next to this repo). It checks the version and every heading against the published pages. "I agree" is stored on the device only (no consent endpoint). |
| Push notifications | **Not set up.** The API has nowhere to store a device token, and Firebase project `chumme-e9468` only registers `com.chumme.app`, not `com.chumme.app.dev`. Needs both before `firebase_messaging` goes in. |
| Voice notes | Playback via `just_audio`, one player per open room (RN gave each bubble its own, so two clips could overlap). Recording: with nothing typed, the chat input's mic records a note (AAC `.m4a`, as RN), stopped by the button or the time limit; the match room's composer uses the same recorder (`providers/voice_recording.dart`). |
| Collab tab | `features/collab/`. **Ported:** the hub; Room Browser (room list, create public / private, which opens the room overview); Music Playlist (library with All / Songs / Artists / Albums / Playlists, playlist, artist, album and Liked Songs detail, create / edit / delete / reorder / add songs, track menu, queue sheet, mini player); Upload Song (the library's + menu) and Edit Lyrics (the track menu); the full-screen player (RN `song-details`); song list; room overview (with share invite: copy the code or link, or Share via Message, which opens the system share sheet through `share_plus`); lobby; joining a room from the Room Browser (asks for the code if the room is private); the karaoke screen (RN `lyrics-recording`, see Karaoke screen below); My Recordings (route `/my-recordings`, opened from the hub, the room overview's Recordings and the karaoke screen's My Songs: your saved takes, played in place one at a time, with delete and a copy-link share). **Not ported:** the standalone Create Room and Join Private Room screens, `collab-song-details`, the `active-singing` stand-in the lobby points at, the song list's Upload button (upload is in the library instead), library search and its coach marks. The Room Browser's Create tab leaves out RN's "Invite link" block: RN fills it with a made-up link and (for private rooms) a code that isn't the one the room gets; the real code and link are on the room overview's Share Invite. |
| Music player | One app-wide player, `playerProvider` (RN `usePlayerStore` + `useMusicPlayer`, merged), on `just_audio`. It tries the HLS stream URL first and falls back to the file URL, like RN. The track, queue, history, place, shuffle and repeat are saved on the device per account (`playerSessionStoreProvider`, RN's `player-store` key) and come back on the next run, paused; the track loads only when it's played, so opening the app doesn't count a play. Signing out empties the player. It plays on in the background, with the Android media notification, lock-screen and Control Center controls and headset buttons, through `audio_service` (`mediaControlsProvider`, `media_controls.dart`; the manifest's service and `MainActivity extends AudioServiceActivity` belong to it). Unplugged headphones and calls pause it; it doesn't resume by itself after a call, since Android 12+ may refuse to restart a paused foreground service from the background. Leaving the library stops playback, as RN does. Liked songs are saved on the device per account (`likedSongsProvider`, key `liked-songs`; RN keeps them in `player-store`), so the hearts fill in at once and offline; `GET /music/liked` then replaces the saved list, so the server has the last word (RN merges the two, which keeps a song unliked elsewhere). Liking and unliking still need the server. The song list reads lengths the server doesn't have from the audio file (`probedDurationProvider`, RN `useSongDurations`), three files at a time, once per file per run; until then, or when the file won't say, it shows `--:--`. Unlike RN, only the rows on screen are read. |
| Room flow | Song list with a room tells the room the first pick (`select_song`) and opens the karaoke screen as the host, as RN does; the other picks are queued once it has joined. Joining from the Room Browser (`POST /:id/join`) opens the same screen as a guest. The lobby is only reachable in RN from `collab-song-details` and Join Private Room, neither of which is ported, so nothing opens it now. Its member list is real; ready, mute and remove are local to the screen, as in RN where the lobby is still a stand-in, and Start Session counts down and then says the singing session isn't available. Leaving a room you own asks first (RN closes it without asking). |
| ElevenLabs | **The app holds no ElevenLabs key**; RN builds one into the app (`EXPO_PUBLIC_ELEVENLABS_API_KEY`), where anyone can read it back out and bill us. Everything goes through the API, which has the key. **The API endpoints aren't built yet**; until they are, uploaded songs keep their evenly spread lyrics. The contract the app expects (all with the usual bearer token): **Lyric timing**: `GET /api/v1/music/:id/word-timings?languageCode=` → `{ words: [{ text, start, end, type }] }`, Scribe's `words` array passed on as is (`spacing` entries are skipped). The server transcribes the song's own audio with `scribe_v2` and should keep the result per audio file: the words don't change when the lyrics do, so the app re-aligns an edit without another transcription. The app waits up to 3 minutes. Any error leaves the lyrics as they were. **Text-to-speech**: `POST /api/v1/voice/speech` `{ text }` → `audio/mpeg` bytes. The server picks the voice and model (RN: voice `pvtNhC0dceaRGTXfVxh2`, `eleven_flash_v2_5`, `mp3_44100_64`, stability 0.5, similarity 0.75), caps the text length and rate-limits per user. The app strips markdown first. **Realtime Scribe**: `POST /api/v1/voice/scribe-token` → `{ token }` from ElevenLabs `POST /v1/single-use-token/realtime_scribe`; the app opens `wss://api.elevenlabs.io/v1/speech-to-text/realtime?model_id=scribe_v2_realtime&token=…` with it, so the audio doesn't pass through the API. A token works once and lapses after 15 minutes, so the app fetches one per connection. The client is `core/voice/voice_api.dart`; nothing uses TTS or Scribe yet (AI chat isn't ported). RN's `useScribeV2Realtime` isn't actually realtime: it records a file and posts it to batch `speech-to-text` with the key, so the AI chat port should use the realtime socket instead of copying it. |
| Karaoke screen | `features/collab/screens/lyrics_recording_screen.dart`, route `/lyrics-recording` (full-screen over the tabs, like RN's root route). The controller (`providers/karaoke_controller.dart`) ports RN's `useLyricsRecordingCore`, `useLyricsStudioEvents`, `useLyricsSessionEffects`, `useRecordingControls`, `useTakeActions` and `useVoiceCollector`; the widgets are in `widgets/karaoke/`. **Roles:** the host (picked the song) records, retakes, previews, saves and drags the progress bar; a singer's mic and the track start with the host's take; a listener hears the track and can Request to Sing. **A take:** 3-2-1 in the room (`recording_countdown`), then the host's mic, the track, and `POST /start-recording`; everyone's device then uploads its own take to S3 and confirms it with an acked `audio_chunk`; Save asks the server to merge (`POST /save-recording`) and waits for `recording_saved`. Stage mode, the status line, the queue sheet with song search, singer requests, the three first-run tours (same flag names as RN) and the screen-reader behaviour are all there. **Differences from RN:** the song's real cover is shown (RN hard-codes a stock photo); opening the screen pauses the music player, which would otherwise play over the take. **Not ported:** RN's `join_lyrics_session` / `sync_playback_position` events (the server has no handler for them), word-level lyric highlight (RN never supplies word timings), and the bundled sample songs RN falls back to when the API can't load one. My Songs opens My Recordings over the screen, as RN does. Uploaded songs have only plain lyrics, spread evenly, until the API's word timings for the song arrive; the lines are then aligned to them and cached on the device (see ElevenLabs). **Untested on a device:** recording while the track plays (iOS audio session, Android audio focus) and the real socket; the logic is covered by `karaoke_*_test.dart` against fakes. |
