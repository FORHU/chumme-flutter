# RN → Flutter parity checklist

One row per screen in `chumme-app-v3/app/`, checked on Oct 26 against RN `690c8e1` and Flutter `main`
at `78f370e`. Update a row in the same PR as the screen.

**Status:** **done** = ported and reachable the way RN reaches it · **partial** = ported, with the gaps
in Notes · **not started** · **out of scope** = dropped on Oct 12 (Discover tab, create post, trending,
rising stars, AI chat), or RN itself never opens it.

**Endpoints** are the RN screen's REST calls under `/api/v1` (`:id` = a path id). Socket events and
S3 uploads are named in Notes. Flutter files are under `lib/features/`.

## Summary

| Status | Screens |
| --- | --- |
| done | 34 |
| partial | 6 |
| not started | 3 |
| out of scope | 8 |

## Auth and onboarding

| RN route | Status | Flutter file | Endpoints | Notes |
| --- | --- | --- | --- | --- |
| `index.tsx` | done | `shell/splash_screen.dart` | none | Redirects by sign-in state, as RN. |
| `(auth)/onboarding.tsx` | done | `auth/screens/onboarding_intro_screen.dart` | none | Intro slides, the signed-out start. |
| `(auth)/login.tsx` | done | `auth/screens/login_screen.dart` | `POST /auth/login`, `POST /auth/google-sso` | RN's Facebook button is not in Flutter (`POST /auth/facebook-sso`). |
| `(auth)/signup.tsx` | done | `auth/screens/signup_screen.dart` | `POST /auth/register` | |
| `(auth)/verify-email.tsx` | done | `auth/screens/verify_email_screen.dart` | `POST /auth/verify-email`, `POST /auth/resend-verification-otp` | |
| `(auth)/verify-otp.tsx` | done | `auth/screens/verify_otp_screen.dart` | `POST /auth/verify-otp`, `POST /auth/resend-verification-otp` | |
| `(auth)/forgot-password.tsx` | done | `auth/screens/forgot_password_screen.dart` | `POST /auth/forgot-password` | |
| `(auth)/reset-password.tsx` | done | `auth/screens/reset_password_screen.dart` | `POST /auth/reset-password` | |
| `(auth)/permissions.tsx` | done | `auth/screens/permissions_screen.dart` | `POST /onboarding/complete` | |
| `(auth)/connect-google.tsx` | out of scope | none | `POST /onboarding/connect-google` | Nothing in RN opens it: it's only registered in `_layout.tsx`. |

## Circles (community)

| RN route | Status | Flutter file | Endpoints | Notes |
| --- | --- | --- | --- | --- |
| `(tabs)/index.tsx` | done | `app/router.dart` | none | Redirect to the Circles tab. |
| `(tabs)/community/index.tsx` | done | `community/screens/circles_screen.dart` | `GET /chumme-categories`, `POST /chumme-categories/create`, `DELETE /chumme-categories/:id`, `GET /chumme-subcategories/category/:id`, `POST /chumme-subcategories/create`, `DELETE /chumme-subcategories/:id` | Mapbox globe; details in `CIRCLES-PARITY-CHECKLIST.md` (chumme root). |
| `(tabs)/community/subcategory.tsx` | done | `community/screens/subcategory_screen.dart` | `GET /chumme-subcategories/category/:id`, `POST /chumme-subcategories/create`, `DELETE /chumme-subcategories/:id` | |
| `(tabs)/community/chat-room.tsx` | done | `community/screens/chat_room_screen.dart` | `POST /user-chat/join/:id`, `DELETE /user-chat/leave/:id`, `GET /room-messages/:id`, `POST /files/get-upload-url` | Socket `join_room`, `send_message_to_room`; voice notes upload to S3. |

## Sports

| RN route | Status | Flutter file | Endpoints | Notes |
| --- | --- | --- | --- | --- |
| `(tabs)/sports/index.tsx` | partial | `sports/screens/sports_screen.dart` | `GET /sports/fixtures`, `GET /sports/leagues` | Missing: first-run tutorial, refetch when the tab regains focus. |
| `(tabs)/sports/match.tsx` | partial | `sports/screens/match_room_screen.dart` | `GET /sports/fixtures`, `GET /sports/fixtures/:id/messages`, `POST /files/get-upload-url` | Socket `sport_join`, `sport_message`. Missing: stadium sound, tutorial, crest spin, crest backdrop, rival auto-play. Bot posts arrive by refetch, since the API never broadcasts them. |

## Collab

| RN route | Status | Flutter file | Endpoints | Notes |
| --- | --- | --- | --- | --- |
| `(tabs)/collaboration/index.tsx` | done | `collab/screens/collab_screen.dart` | none | |
| `(tabs)/collaboration/room-browser.tsx` | done | `collab/screens/room_browser_screen.dart` | `GET /music-studios/joined`, `GET /music-studios/my-studios`, `POST /music-studios/create`, `POST /music-studios/:id/join`, `DELETE /music-studios/:id` | |
| `(tabs)/collaboration/create-room.tsx` | done | `collab/widgets/create_room_form.dart` | `POST /music-studios/create` | Folded into the Room Browser's Create tab. RN opens it from collab-song-details. |
| `(tabs)/collaboration/join-private-room.tsx` | done | `collab/widgets/room_browser/room_code_sheet.dart`, `collab/screens/join_room_link_screen.dart` | `POST /music-studios/:id/join` | The code sheet in the Room Browser, and invite links. |
| `(tabs)/collaboration/room-overview.tsx` | done | `collab/screens/room_overview_screen.dart` | `GET /music-studios/:id`, `GET /music-studios/:id/users`, `PATCH /music-studios/:id`, `PATCH /music-studios/:id/members/:id/role`, `POST /music-studios/:id/leave` | |
| `(tabs)/collaboration/lobby.tsx` | partial | `collab/screens/lobby_screen.dart` | none | Ported, but nothing opens it (Z-03). |
| `(tabs)/collaboration/active-singing.tsx` | not started | none | none | The lobby's stand-in screen; follows Z-03's decision on the lobby. |
| `(tabs)/collaboration/collab-song-details.tsx` | not started | none | `POST /music-studios/:id/join` | W3-04. RN opens it from song-list. |
| `(tabs)/collaboration/song-list.tsx` | partial | `collab/screens/song_list_screen.dart` | `GET /search`, `GET /playlists/:id` | Missing: the Upload button. Upload Song itself is ported (see below). |
| `(tabs)/collaboration/song-details.tsx` | done | `collab/screens/song_details_screen.dart` | `POST /playlists/create`, `POST /playlists/:id/tracks` | The full-screen player. |
| `(tabs)/collaboration/playlist.tsx` | partial | `collab/screens/playlist_screen.dart`, `collab/screens/collection_screens.dart` | `GET /music/list`, `GET /music/trending`, `GET /artists/with-music`, `GET /playlists/list`, `GET /playlists/:id`, `POST /playlists/create`, `PATCH /playlists/:id`, `DELETE /playlists/delete/:id`, `POST /playlists/:id/tracks`, `DELETE /playlists/:id/tracks/:id`, `GET /search` | Missing: library search and coach marks (W2-05). |
| `(tabs)/collaboration/recordings.tsx` | done | `collab/screens/my_recordings_screen.dart` | `POST /music-records`, `DELETE /music-records/:id` | Same screen as my-recordings, as in RN. |
| `(collaboration)/my-recordings.tsx` | done | `collab/screens/my_recordings_screen.dart` | `POST /music-records`, `DELETE /music-records/:id` | |
| `(collaboration)/lyrics-recording.tsx` | done | `collab/screens/lyrics_recording_screen.dart` | `GET /music/:id`, `GET /playlists/:id`, `GET /search`, `POST /music-studios/:id/start-recording`, `POST /music-studios/:id/stop-recording`, `POST /music-studios/:id/preview-recording`, `POST /music-studios/:id/save-recording`, `DELETE /music-studios/:id` | Socket studio events; takes upload to S3. Untested on a device (X-06). |
| `(collaboration)/upload-song.tsx` | done | `collab/screens/upload_song_screen.dart` | `POST /music/create` | The audio and cover go to S3 first. |
| `(collaboration)/song-selection.tsx` | out of scope | none | none | Nothing in RN opens it: it's only registered in `_layout.tsx`. |
| `(collaboration)/record-sample.tsx` | not started | none | `POST /music-records` | W4-02. Only song-selection opens it, so no RN user can reach it today. Confirm with the lead before porting. |
| `album/[id].tsx` | done | `collab/screens/collection_screens.dart` | `POST /playlists/:id/tracks` | |
| `song/[id].tsx` | done | `collab/screens/shared_song_screen.dart` | `GET /music/:id`, `POST /playlists/create`, `POST /playlists/:id/tracks` | A shared song link. |

## Profile, settings and moderation

| RN route | Status | Flutter file | Endpoints | Notes |
| --- | --- | --- | --- | --- |
| `(tabs)/profile.tsx` | partial | `profile/screens/profile_screen.dart` | `GET /users/me`, `PATCH /users/me`, `POST /files/get-upload-url`, `DELETE /music-records/:id` | Missing: first-visit coach marks, library search. Level card is placeholder data, as in RN. |
| `user/[userId].tsx` | done | `profile/screens/user_profile_screen.dart` | `GET /users/:id`, `GET /posts`, `POST /users/:id/block`, `DELETE /users/:id/block` | |
| `blocked-accounts.tsx` | done | `moderation/screens/blocked_accounts_screen.dart` | `GET /users/me/blocks`, `POST /users/:id/block`, `DELETE /users/:id/block` | |
| `report.tsx` | done | `moderation/screens/report_screen.dart` | `POST /reports`, `POST /users/:id/block` | |
| `settings.tsx` | done | `settings/screens/settings_screen.dart` | none | Help Center, Rate Chumme and App Tutorial left out: they did nothing in RN. |
| `security-login.tsx` | done | `settings/screens/security_login_screen.dart` | `POST /auth/change-password/request`, `POST /auth/change-password/confirm`, `POST /auth/change-email/request`, `POST /auth/change-email/confirm`, `POST /auth/change-email/cancel` | |
| `notifications.tsx` | done | `settings/screens/notifications_screen.dart` | none | Saved on the device, as in RN. "Transactional" and "Reminders" left out. |
| `privacy.tsx` | done | `settings/screens/privacy_screen.dart` | `DELETE /users/me` | Download my data shares the same device-only JSON as RN (`settings/data/data_export.dart`). Discovery preferences is left out (broken in RN, see below). |
| `discovery-preferences.tsx` | out of scope | none | `GET /social-discovery`, `PUT /social-discovery`, `GET /chumme-categories` | Dropped on Oct 26 (was W1-04): broken in RN. It reads the GET reply's `data`, but the API answers `{ discovery }`, so saved choices never show; and the PUT sends only `categoryIds`, while the API requires `subCategoryIds` too (at least 3), so every save is refused with a 400. |
| `privacy-policy.tsx` | done | `settings/legal/legal_document_screen.dart` | none | |
| `terms.tsx` | done | `settings/legal/legal_document_screen.dart` | none | |

## Out of scope (Oct 12)

| RN route | Status | Flutter file | Endpoints | Notes |
| --- | --- | --- | --- | --- |
| `(tabs)/discover.tsx` | out of scope | none | `GET /feed`, `GET /discovery/trending`, and others | Hidden in RN. |
| `(tabs)/ai-chat.tsx` | out of scope | none | `POST /conversations`, `GET /conversations/:id/messages`, and others | Hidden in RN. |
| `create-post.tsx` | out of scope | none | `POST /posts`, `POST /files/get-upload-url` | |
| `trending.tsx` | out of scope | none | `GET /discovery/trending`, and others | |
| `rising-stars.tsx` | out of scope | none | `GET /discovery/rising-stars` | |
