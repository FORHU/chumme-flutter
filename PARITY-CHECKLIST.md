# Parity checklist — RN → Flutter

One row per route file in `chumme-app-v3/app/` (51, excluding `_layout.tsx`).
A row is ✅ only when the Flutter screen calls the same endpoints, has the same
validation, and shows the same loading / empty / error states as RN.

**Status:** ⬜ not started · 🟡 partial · ✅ done · ❌ blocked (write the reason in Notes)

**Endpoints** were pulled automatically by following each screen's imports
into `services/api/`, so treat them as a starting list: confirm against the RN
code when you build the screen, and fix the row if it's wrong. Screens that
import a whole service list every endpoint in it.

**Sprint:** D# = Sprint 1 day (FLUTTER-MIGRATION-PLAN.md) · S2–S4 = later sprints.

| # | Sprint | RN route | RN lines | Flutter route | Status | REST endpoints | Realtime | Notes |
|---|---|---|---|---|---|---|---|---|
| 1 | D2 | `/index` | 48 | `/splash (redirect)` | 🟡 core splash + auth redirect done; RN onboarding-route logic not yet | — |  | |
| 2 | D4 | `/(auth)/forgot-password` | 34 | `/forgot-password` | ⬜ | `POST /auth/forgot-password` |  | |
| 3 | D4 | `/(auth)/login` | 34 | `/login` | 🟡 minimal working login (core test); real UI on D4 | `POST /auth/login`<br>`POST /auth/google-sso` |  | |
| 4 | D4 | `/(auth)/reset-password` | 34 | `/reset-password` | ⬜ | `POST /auth/reset-password` |  | |
| 5 | D4 | `/(auth)/signup` | 34 | `/signup` | ⬜ | `POST /auth/register`<br>`POST /auth/google-sso` |  | |
| 6 | D4 | `/(auth)/verify-email` | 34 | `/verify-email` | ⬜ | `POST /auth/verify-email`<br>`POST /auth/resend-verification-otp` |  | |
| 7 | D4 | `/(auth)/verify-otp` | 34 | `/verify-otp` | ⬜ | `POST /auth/verify-otp`<br>`POST /auth/resend-verification-otp` |  | |
| 8 | D5 | `/(auth)/connect-google` | 269 | `/connect-google` | ⬜ | `POST /onboarding/connect-google` |  | |
| 9 | D5 | `/(auth)/onboarding` | 34 | `/onboarding` | ⬜ | `POST /onboarding/artists`<br>`POST /onboarding/discovery`<br>`POST /onboarding/complete` |  | |
| 10 | D5 | `/(auth)/permissions` | 251 | `/permissions` | ⬜ | — |  | |
| 11 | D6 | `/(tabs)/index` | 6 | `/home` | ⬜ | `GET /feed`<br>`GET /feed/personalized`<br>`(see modules/feed — re-export)` |  | |
| 12 | D6 | `/create-post` | 328 | `/create-post` | ⬜ | `POST /files`<br>`POST /files/get-upload-url`<br>`POST /music-library`<br>`POST /music-library/get-upload-url`<br>`POST /posts` |  | |
| 13 | D6 | `/notifications` | 588 | `/notifications` | ⬜ | — |  | |
| 14 | D7 | `/(tabs)/profile` | 392 | `/profile` | ⬜ | `DELETE /music-records/:id`<br>`DELETE /playlists/:id/tracks/:id`<br>`DELETE /playlists/delete/:id`<br>`GET /artists`<br>`GET /artists/me`<br>`GET /artists/with-music`<br>`GET /bookmark/me`<br>`GET /discovery/rising-stars`<br>`GET /discovery/trending`<br>`GET /feed`<br>`GET /music/:id/stream`<br>`GET /music/list`<br>`GET /music/trending`<br>`GET /playlists/:id`<br>`GET /playlists/list`<br>`GET /search`<br>`PATCH /playlists/:id`<br>`POST /bookmark/upsert`<br>`POST /feed/:id/like`<br>`POST /files`<br>`POST /files/get-upload-url`<br>`POST /music-library`<br>`POST /music-library/get-upload-url`<br>`POST /playlists/:id/tracks`<br>`POST /playlists/create`<br>`POST /posts/:id/like`<br>`POST /reels/:id/share` |  | |
| 15 | D7 | `/blocked-accounts` | 295 | `/blocked-accounts` | ⬜ | `DELETE /users/:id/block`<br>`GET /users/me/blocks`<br>`POST /users/:id/block` |  | |
| 16 | D7 | `/report` | 537 | `/report` | ⬜ | `DELETE /users/:id/block`<br>`GET /users/me/blocks`<br>`POST /reports`<br>`POST /users/:id/block` |  | |
| 17 | D7 | `/user/[userId]` | 513 | `/user/:userId` | ⬜ | `DELETE /users/:id/block`<br>`GET /posts`<br>`GET /users/:id`<br>`GET /users/me/blocks`<br>`POST /users/:id/block` |  | |
| 18 | D8 | `/(tabs)/discover` | 162 | `/discover` | ⬜ | `GET /artists`<br>`GET /artists/me`<br>`GET /artists/with-music`<br>`GET /bookmark/me`<br>`GET /discovery/rising-stars`<br>`GET /discovery/trending`<br>`GET /feed`<br>`GET /feed/:id/comments`<br>`GET /posts/:id/comments`<br>`POST /bookmark/upsert`<br>`POST /feed/:id/comment`<br>`POST /feed/:id/like`<br>`POST /posts/:id/comment`<br>`POST /posts/:id/like`<br>`POST /reels/:id/share` |  | |
| 19 | D8 | `/album/[id]` | 122 | `/album/:id` | ⬜ | `POST /playlists/:id/tracks` |  | |
| 20 | D8 | `/discovery-preferences` | 289 | `/discovery-preferences` | ⬜ | `GET /chumme-categories`<br>`GET /social-discovery`<br>`PUT /social-discovery` |  | |
| 21 | D8 | `/rising-stars` | 307 | `/rising-stars` | ⬜ | `GET /discovery/rising-stars` |  | |
| 22 | D8 | `/song/[id]` | 97 | `/song/:id` | ⬜ | `DELETE /playlists/:id/tracks/:id`<br>`DELETE /playlists/delete/:id`<br>`GET /artists`<br>`GET /artists/me`<br>`GET /artists/with-music`<br>`GET /music/:id`<br>`GET /music/:id/stream`<br>`GET /music/list`<br>`GET /music/trending`<br>`GET /playlists/:id`<br>`GET /playlists/list`<br>`GET /search`<br>`PATCH /playlists/:id`<br>`POST /files`<br>`POST /files/get-upload-url`<br>`POST /music-library`<br>`POST /music-library/get-upload-url`<br>`POST /playlists/:id/tracks`<br>`POST /playlists/create` |  | |
| 23 | D8 | `/trending` | 148 | `/trending` | ⬜ | `GET /bookmark/me`<br>`GET /discovery/rising-stars`<br>`GET /discovery/trending`<br>`GET /feed`<br>`GET /feed/:id/comments`<br>`GET /posts/:id/comments`<br>`POST /bookmark/upsert`<br>`POST /feed/:id/comment`<br>`POST /feed/:id/like`<br>`POST /posts/:id/comment`<br>`POST /posts/:id/like`<br>`POST /reels/:id/share` |  | |
| 24 | D9 | `/(tabs)/community/chat-room` | 505 | `/community/chat-room` | ⬜ | `DELETE /user-chat/leave/:id`<br>`GET /room-messages/:id`<br>`POST /files`<br>`POST /files/get-upload-url`<br>`POST /music-library`<br>`POST /music-library/get-upload-url`<br>`POST /user-chat/join/:id` | socket: join_room, leave_room, send_message_to_room (on: join_room_success, send_message_to_room, circle_presence_update) | |
| 25 | D9 | `/(tabs)/community/index` | 448 | `/community` | ⬜ | `DELETE /chumme-categories/:id`<br>`DELETE /chumme-subcategories/:id`<br>`DELETE /music-records/:id`<br>`DELETE /playlists/:id/tracks/:id`<br>`DELETE /playlists/delete/:id`<br>`GET /chumme-categories`<br>`GET /chumme-subcategories/category/:id`<br>`GET /discovery/rising-stars`<br>`GET /discovery/trending`<br>`GET /feed`<br>`PATCH /playlists/:id`<br>`POST /chumme-categories/create`<br>`POST /chumme-subcategories/create`<br>`POST /feed/:id/like`<br>`POST /playlists/:id/tracks`<br>`POST /playlists/create`<br>`POST /posts/:id/like`<br>`POST /reels/:id/share` |  | |
| 26 | D9 | `/(tabs)/community/subcategory` | 233 | `/community/subcategory` | ⬜ | `DELETE /chumme-subcategories/:id`<br>`DELETE /music-records/:id`<br>`DELETE /playlists/:id/tracks/:id`<br>`DELETE /playlists/delete/:id`<br>`GET /chumme-subcategories/category/:id`<br>`GET /discovery/rising-stars`<br>`GET /discovery/trending`<br>`GET /feed`<br>`PATCH /playlists/:id`<br>`POST /chumme-subcategories/create`<br>`POST /feed/:id/like`<br>`POST /playlists/:id/tracks`<br>`POST /playlists/create`<br>`POST /posts/:id/like`<br>`POST /reels/:id/share` |  | |
| 27 | D10 | `/(tabs)/ai-chat` | 532 | `/ai-chat` | ⬜ | `DELETE /conversations/:id`<br>`GET /bookmark/me`<br>`GET /conversations`<br>`GET /conversations/:id/messages`<br>`GET /youtube/search`<br>`PATCH /conversations/:id/title`<br>`POST /bookmark/upsert`<br>`POST /conversations` | SSE (POST stream; events type chunk / complete / error) | |
| 28 | D10 | `/privacy` | 308 | `/privacy` | ⬜ | `DELETE /users/me`<br>`GET /users/me/blocks` |  | |
| 29 | D10 | `/privacy-policy` | 28 | `/privacy-policy` | ⬜ | — |  | |
| 30 | D10 | `/security-login` | 101 | `/security-login` | ⬜ | `POST /auth/change-email/cancel`<br>`POST /auth/change-email/confirm`<br>`POST /auth/change-email/request`<br>`POST /auth/change-password/confirm`<br>`POST /auth/change-password/request` |  | |
| 31 | D10 | `/settings` | 183 | `/settings` | ⬜ | — |  | |
| 32 | D10 | `/terms` | 24 | `/terms` | ⬜ | — |  | |
| 33 | S2 | `/(collaboration)/song-selection` | 222 |  | ⬜ | `GET /music/list` |  | |
| 34 | S2 | `/(tabs)/collaboration/collab-song-details` | 94 |  | ⬜ | `DELETE /playlists/:id/tracks/:id`<br>`DELETE /playlists/delete/:id`<br>`GET /artists`<br>`GET /artists/me`<br>`GET /artists/with-music`<br>`GET /music/:id/stream`<br>`GET /music/list`<br>`GET /music/trending`<br>`GET /playlists/:id`<br>`GET /playlists/list`<br>`GET /search`<br>`PATCH /playlists/:id`<br>`POST /files`<br>`POST /files/get-upload-url`<br>`POST /music-library`<br>`POST /music-library/get-upload-url`<br>`POST /music-studios/:id/join`<br>`POST /playlists/:id/tracks`<br>`POST /playlists/create` |  | |
| 35 | S2 | `/(tabs)/collaboration/create-room` | 100 |  | ⬜ | `DELETE /music-studios/:id`<br>`GET /music-studios/:id`<br>`GET /music-studios/:id/users`<br>`GET /music-studios/joined`<br>`GET /music-studios/my-studios`<br>`PATCH /music-studios/:id`<br>`PATCH /music-studios/:id/members/:id/role`<br>`POST /music-studios/:id/join`<br>`POST /music-studios/:id/leave`<br>`POST /music-studios/:id/preview-recording`<br>`POST /music-studios/:id/save-recording`<br>`POST /music-studios/:id/start-recording`<br>`POST /music-studios/:id/stop-recording`<br>`POST /music-studios/create` |  | |
| 36 | S2 | `/(tabs)/collaboration/index` | 51 |  | ⬜ | — |  | |
| 37 | S2 | `/(tabs)/collaboration/join-private-room` | 142 |  | ⬜ | `DELETE /music-studios/:id`<br>`POST /music-studios/:id/join` |  | |
| 38 | S2 | `/(tabs)/collaboration/lobby` | 71 |  | ⬜ | `DELETE /playlists/:id/tracks/:id`<br>`DELETE /playlists/delete/:id`<br>`GET /music/:id/stream`<br>`GET /music/list`<br>`GET /music/trending`<br>`GET /playlists/:id`<br>`GET /playlists/list`<br>`GET /search`<br>`PATCH /playlists/:id`<br>`POST /playlists/:id/tracks`<br>`POST /playlists/create` |  | |
| 39 | S2 | `/(tabs)/collaboration/playlist` | 21 |  | ⬜ | `DELETE /playlists/:id/tracks/:id`<br>`DELETE /playlists/delete/:id`<br>`GET /artists`<br>`GET /artists/me`<br>`GET /artists/with-music`<br>`GET /music/:id/stream`<br>`GET /music/list`<br>`GET /music/trending`<br>`GET /playlists/:id`<br>`GET /playlists/list`<br>`GET /search`<br>`PATCH /playlists/:id`<br>`POST /files`<br>`POST /files/get-upload-url`<br>`POST /music-library`<br>`POST /music-library/get-upload-url`<br>`POST /playlists/:id/tracks`<br>`POST /playlists/create` |  | |
| 40 | S2 | `/(tabs)/collaboration/room-browser` | 167 |  | ⬜ | `DELETE /music-studios/:id`<br>`DELETE /playlists/:id/tracks/:id`<br>`DELETE /playlists/delete/:id`<br>`GET /music-studios/:id`<br>`GET /music-studios/:id/users`<br>`GET /music-studios/joined`<br>`GET /music-studios/my-studios`<br>`GET /music/:id/stream`<br>`GET /music/list`<br>`GET /music/trending`<br>`GET /playlists/:id`<br>`GET /playlists/list`<br>`GET /search`<br>`PATCH /music-studios/:id`<br>`PATCH /music-studios/:id/members/:id/role`<br>`PATCH /playlists/:id`<br>`POST /music-studios/:id/join`<br>`POST /music-studios/:id/leave`<br>`POST /music-studios/:id/preview-recording`<br>`POST /music-studios/:id/save-recording`<br>`POST /music-studios/:id/start-recording`<br>`POST /music-studios/:id/stop-recording`<br>`POST /music-studios/create`<br>`POST /playlists/:id/tracks`<br>`POST /playlists/create` | socket (35 events, karaoke) | |
| 41 | S2 | `/(tabs)/collaboration/room-overview` | 175 |  | ⬜ | `DELETE /music-studios/:id`<br>`GET /music-studios/:id`<br>`GET /music-studios/:id/users`<br>`GET /music-studios/joined`<br>`GET /music-studios/my-studios`<br>`PATCH /music-studios/:id`<br>`PATCH /music-studios/:id/members/:id/role`<br>`POST /music-studios/:id/join`<br>`POST /music-studios/:id/leave`<br>`POST /music-studios/:id/preview-recording`<br>`POST /music-studios/:id/save-recording`<br>`POST /music-studios/:id/start-recording`<br>`POST /music-studios/:id/stop-recording`<br>`POST /music-studios/create` | socket (35 events, karaoke) | |
| 42 | S2 | `/(tabs)/collaboration/song-details` | 21 |  | ⬜ | `DELETE /playlists/:id/tracks/:id`<br>`DELETE /playlists/delete/:id`<br>`GET /artists`<br>`GET /artists/me`<br>`GET /artists/with-music`<br>`GET /music/:id/stream`<br>`GET /music/list`<br>`GET /music/trending`<br>`GET /playlists/:id`<br>`GET /playlists/list`<br>`GET /search`<br>`PATCH /playlists/:id`<br>`POST /files`<br>`POST /files/get-upload-url`<br>`POST /music-library`<br>`POST /music-library/get-upload-url`<br>`POST /playlists/:id/tracks`<br>`POST /playlists/create` |  | |
| 43 | S2 | `/(tabs)/collaboration/song-list` | 134 |  | ⬜ | `DELETE /playlists/:id/tracks/:id`<br>`DELETE /playlists/delete/:id`<br>`GET /artists`<br>`GET /artists/me`<br>`GET /artists/with-music`<br>`GET /music/:id/stream`<br>`GET /music/list`<br>`GET /music/trending`<br>`GET /playlists/:id`<br>`GET /playlists/list`<br>`GET /search`<br>`PATCH /playlists/:id`<br>`POST /files`<br>`POST /files/get-upload-url`<br>`POST /music-library`<br>`POST /music-library/get-upload-url`<br>`POST /playlists/:id/tracks`<br>`POST /playlists/create` | socket (35 events, karaoke) | |
| 44 | S3 | `/(collaboration)/lyrics-recording` | 619 |  | ⬜ | `DELETE /music-studios/:id`<br>`GET /music/:id`<br>`GET /playlists/:id`<br>`GET /search`<br>`POST /files`<br>`POST /files/get-upload-url`<br>`POST /music-library`<br>`POST /music-library/get-upload-url`<br>`POST /music-studios/:id/preview-recording`<br>`POST /music-studios/:id/save-recording`<br>`POST /music-studios/:id/start-recording`<br>`POST /music-studios/:id/stop-recording` | socket (35 events, karaoke) | |
| 45 | S3 | `/(collaboration)/my-recordings` | 145 |  | ⬜ | `DELETE /music-records/:id`<br>`POST /music-records` |  | |
| 46 | S3 | `/(collaboration)/record-sample` | 665 |  | ⬜ | `POST /files`<br>`POST /files/get-upload-url`<br>`POST /music-library`<br>`POST /music-library/get-upload-url` |  | |
| 47 | S3 | `/(collaboration)/upload-song` | 322 |  | ⬜ | `DELETE /playlists/:id/tracks/:id`<br>`DELETE /playlists/delete/:id`<br>`GET /artists`<br>`GET /artists/me`<br>`GET /artists/with-music`<br>`GET /music/:id/stream`<br>`GET /music/list`<br>`GET /music/trending`<br>`GET /playlists/:id`<br>`GET /playlists/list`<br>`GET /search`<br>`PATCH /playlists/:id`<br>`POST /music/create`<br>`POST /playlists/:id/tracks`<br>`POST /playlists/create` |  | |
| 48 | S3 | `/(tabs)/collaboration/active-singing` | 52 |  | ⬜ | `GET /playlists/:id`<br>`GET /search` |  | |
| 49 | S3 | `/(tabs)/collaboration/recordings` | 176 |  | ⬜ | `DELETE /music-records/:id`<br>`POST /music-records` |  | |
| 50 | S4 | `/(tabs)/sports/index` | 701 |  | ⬜ | `GET /sports/fixtures`<br>`GET /sports/leagues` |  | |
| 51 | S4 | `/(tabs)/sports/match` | 404 |  | ⬜ | `GET /sports/fixtures`<br>`GET /sports/fixtures/:id/messages`<br>`POST /files`<br>`POST /files/get-upload-url`<br>`POST /music-library`<br>`POST /music-library/get-upload-url` | socket: sport_join, sport_leave, sport_message | |

All endpoint paths above are under `/api/v1`.

## Core (not a screen)

| Item | Status | Notes |
|---|---|---|
| Env config (`--dart-define-from-file`) | ✅ | `lib/app/env.dart`, `env/dev.example.json` |
| Dio client + auth header | ✅ | `lib/core/api/api_client.dart` |
| 401 → refresh → retry / force-logout | ✅ | Same rules as RN `api/client.ts`; verified the endpoints respond on dev |
| Error shape (Nest `message` string or array) | ✅ | `ApiException`; unit-tested |
| Secure token storage | ✅ | RN uses plain AsyncStorage; Flutter uses the keystore |
| Session restore / sign-in / sign-out | ✅ | `AuthSession` (Riverpod) |
| Router + auth guard + tab shell | ✅ | `go_router`, `StatefulShellRoute` |
| Socket.io client | ✅ | Handshake verified against dev (EIO 4); room events are a D9 task |
| SSE client | ✅ | Generic parser; AI chat wiring is D10 |
| Sentry | ✅ | Tagged `platform: flutter` |
| Design system port | ⬜ | D3 — `lib/ds/chumme_theme.dart` is only a seed |
| Icon set | ⬜ | D3 — `phosphor_flutter` doesn't compile on Flutter 3.47; pick a replacement |
| FCM push | ⬜ | D10 |
| Google Sign-In (dev app ID + SHA-1) | ⬜ | D5 — needs a new Android OAuth client for `com.chumme.app.dev` |
