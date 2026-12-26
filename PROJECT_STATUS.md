# Pulse Music engineering log

## Preflight and implementation plan
Empty Tele2Drive folder under WSL2. Windows Flutter 3.50.4 stable and Dart 3.14.4 via cmd.exe (Unix entrypoint has CRLF), Java 21, Android SDK 36, NDK 28, Windows FFmpeg. No connected phone. Use local Windows build mirror for symlinks, Gradle locks and generated files. No supplied Supabase project, media catalog or production key.

1. Scaffold Android com.pulsemusic.app, set dependencies, theme and entry point. Check Gradle, API level, JVM, NDK, manifest and debug build.
2. Build typed catalog and demo repository, shared widgets, GoRouter shell, Riverpod, discovery, search, library and player. Widget-test navigation and sizing.
3. Wire one audio handler to just_audio and the Android session. Test queue, controls and lifecycle. Check mediaPlayback foreground permissions, headset changes and Android background start restrictions.
4. Introduce Supabase migrations, RLS, scoped repositories, Auth redirects and paged search. Exercise SQL and repository contracts.
5. Persist library, playlists, profile, preferences, lyrics, offline media and history. Test state round trips and access isolation.
6. Refine responsive screens, transitions, artwork, error feedback and accessibility. Check small viewports.
7. Run analyzer, unit, widget and integration tests. Verify Android launch, notification, lock screen and interruptions where hardware permits.
8. Add identity assets and external signing config. Build and verify APK and bundle. Document setup, evidence and any remaining release gates.

## Status
All eight phases have development implementations. The latest device tests used a Moto G54 5G with Android 15. Earlier Android 16 emulator checks remain recorded below. This is a locally signed development delivery.

| Phase | Evidence and remaining work |
| --- | --- |
| 1. Project setup | Android project builds and launches. |
| 2. UI and navigation | Guest navigation, search and player tests pass. |
| 3. Audio | Local playback passes on hardware. Background, lock screen and notification checks passed on the emulator. Repeat these on a physical phone and verify interruptions and Bluetooth. |
| 4. Backend | SQL ownership tests and HTTP tests pass locally. Hosted Auth, OAuth, storage and multi-user sync still need a test project. |
| 5. Features | Local playlists, likes, lyrics timing, settings UI and offline operations have test coverage. Live uploads, licensed content and synchronized lyrics require deployment testing. |
| 6. UI refinement | Compact layout tests and landscape player tests pass. Larger text, TalkBack and split-screen acceptance remain. |
| 7. Testing | Analysis, 23 unit and widget tests and two physical Android integration tests passed. Device and backend acceptance remain open as listed above. |
| 8. Release | Local signing and packaging configured. Store signing, rights clearance and policy review remain. |

## Engineering checkpoints
- Phase 1 builds on the Windows host at D:\PulseBuild_26dec. Files include android/, pubspec.yaml and lockfile, analysis_options.yaml, lib/main.dart, lib/app/theme.dart and tool/check.cmd. The initial launch test passed. Kotlin cache errors across drive letters were fixed with kotlin.incremental=false. Debug APK built. Keep build intermediates off the Tele2Drive mount.
- Phase 2 adds lib/app/app.dart, lib/shared/, lib/features/{home,search,library,catalog,player} and assets/{images,demo_audio}. Original cover art and six 20-second Sound instrumentals, no third-party recordings. Widget tests pass for navigation, search, profile and compact playlist editing.
- Phase 3 adds player/handler.dart, order.dart, player.dart, AndroidManifest.xml, MainActivity.kt and test/order_test.dart. A single AudioService handler owns just_audio, shuffle, repeat, notification metadata and resume. Queue tests pass. The API 36 playback test passed. A separate release check exposed a stall when the decoder reached the end of a track. The handler now defers source replacement until the synchronous playback listener returns, keeps playback intent during loading and guards against stale completion callbacks. The updated integration test let Solar Flare finish and observed position updates on the next track, then verified manual skipping.
- Phase 4 adds catalog/cloud.dart, auth/auth.dart, config.example.json, supabase/migrations/, seed.sql, tests/ownership.sql. Guest state uses SharedPreferences. Signed-in state uses Supabase and local preferences scoped to the account. PostgreSQL 18.3 ran the migration with local auth and storage stand-ins. The optional tool/seed_catalog.dart SQL was exercised in a rollback transaction with all six tracks. The two-principal RLS transaction passed. Live Auth, OAuth, storage and network tests require a configured test project.
- Phase 5 adds library/edit.dart, library/media.dart, profile/profile.dart, player/lyrics.dart and shared/session.dart. Local persistence, removal, ordering, account isolation, lyrics timing, API mapping and offline error state pass in test/features_test.dart. Uploads and streaming need licensed media. Demo tracks are instrumental.
- Phase 6 uses Material 3, safe areas, responsive art, transitions, search feedback and a shared dark palette. Compact 320x640 smoke test passes.
- Phase 7 automated checks passed. flutter analyze returned no issues and flutter test passed 13 tests including test/cloud_test.dart with a loopback HTTP server for failed authentication, expired session recovery without a refresh token, a dropped HTTP connection followed by a successful retry, and paged queries. integration_test/listening_test.dart passed on an API 36 emulator. It tests playback, automatic transitions, seeking, navigation, pause, resume, next and previous, likes, download and removal and queue access. The test caught a mini-player Material assertion and an off-screen queue button, both fixed and retested.
- Phase 8 local builds generated. External signing config, custom splash and launcher mark in android/app. Local build key excluded from delivery. APK verified with apksigner. The AAB passed jarsigner verification with the expected self-signed certificate and timestamp warnings. The initial release run reused a test plugin registration. Running the normal release build with dependency resolution fixed this. Added the missing Cupertino font and kept notification icons in android/app/src/main/res/raw/keep.xml for resource shrinking. See README.md, docs/QA.md and release/SHA256SUMS.txt.

## Signed APK acceptance on Android 16

The API 36 emulator cold-launched the signed build. The test used the guest catalog, started Solar Flare, opened the player and ran tool/check_media.sh. With the home screen in the background and Android reporting Asleep, playback transitioned to Velvet Hour. Android reported paused positions of 1633 ms and 3279 ms before and after a resume. The script passed. The visible lock-screen play button resumed playback. The notification controls resumed playback, advanced to Day Trip and returned to Velvet Hour. Android collapsed the shade before the last scripted tap. Reopening the notification and tapping pause on Day Trip paused it at 10830 ms. After force-stop and cold launch, the same song loaded paused at 10830 ms. See docs/screenshots for captures of the signed build. These checks measure player and Android session state. Physical audio output remains unverified.

## Open release gates
Physical background audio, interruptions, Bluetooth, headphone removal, notification and lock-screen testing. Production keys and licensed media, Supabase project, policy and terms review. Test expired sessions and concurrent edits with the live backend. No crossfade support in the single-player engine. Do not publish these development builds as production.

## Version 1.1.0 • YouTube discovery

Added lib/features/discovery/{access,discovery,youtube}.dart, updated main.dart, home, search, profile, shared session, pubspec, lockfile, README and docs/QA.md. Tests in test/discovery_test.dart and test/features_test.dart cover the network contract, metadata filters, debounce, quotas, Pulse-only mode and local play counts. A widget test caught a Future returned from a state callback. The corrected version passed all 19 unit and widget tests and flutter analyze reported no issues.

Direct live checks used Google metadata only. The IN chart returned 28 matching tracks and an artist search returned 21. Recent music and podcast queries also returned results. Catalog availability and ordering change over time. Regional charts and filtered view counts do not measure actual listening. Movie and trailer recognition is heuristic. YouTube Music opens externally, with playback behavior controlled by the destination. YouTube content never enters the Pulse player, queue or downloads. The key is device-specific and is excluded from the project, APK and bundle. See README for configuration and restrictions.

Signed Android 1.1.0 build 2 passed an in-place upgrade on the API 36 emulator. The key import was acknowledged after encrypted storage readback. The test confirmed the live regional music chart, most-viewed podcast results, an artist search and the unavailable state when adding the word “trailer”. A Google Play services dialog interrupted the first UI automation attempt on the emulator. After dismissal the check passed. APK and AAB signatures verified, with the expected local certificate warnings. The test did not start external playback. The version 1.0 screenshots and playback checks above refer to the previous release.

## Version 1.2.0 • In-app YouTube playback

Home and Search now use a foreground YouTube IFrame player through Android WebView. The catalog asks for syndicated, embeddable items and checks embedding status before listing. Pulse pauses local audio on entry and pauses YouTube on focus loss or exit. The pinned player supports previous, next, autoplay, favourites and a reorderable queue. Device-only YouTube playlists store IDs separately for each Pulse profile. Metadata is resolved on demand. Previous version notes about opening YouTube Music externally describe version 1.1 only.

Changes include lib/features/discovery/{frame,player,collection,discovery,youtube}.dart, lib/app/app.dart, the search and library screens, shared/session.dart, pubspec and lockfile, tests, README and docs/QA.md.

Static analysis reported no issues. All 23 unit and widget tests passed. The API 36 Android integration test in integration_test/youtube_test.dart passed using a local search fixture and a live, non-musical spoken clip in the official player. It checked the playing event, favourite action, pause on simulated loss of focus and back navigation. Physical phone playback was excluded at the user's request. YouTube availability varies by video, account, region and network. Background and offline playback remain limited to the eligible Pulse catalog.

The signed APK was installed over 1.1.0 on the Moto G54 through ADB. Android reported 1.2.0, build 3. The signing certificate matches the previous release. No on-phone playback testing was performed.

## Version 1.2.1 • Fullscreen playback

The YouTube header opens the existing video in landscape. Android Back returns to the queue. The embed also allows native fullscreen through Android WebView callbacks. The same foreground and focus rules apply in both layouts. Debug installs now have their own application ID so phone tests cannot overwrite the signed user's local data.

Changes include pubspec.yaml, android/app/build.gradle.kts, lib/features/discovery/{player,frame,youtube}.dart, test/{online_player,discovery}_test.dart, integration_test/youtube_test.dart, README.md, PROJECT_STATUS.md and docs/QA.md.

Flutter analysis returned no issues. All 23 unit and widget tests passed. On the Moto G54 5G running Android 15, integration_test/youtube_test.dart used a local search result and a real spoken YouTube clip in WebView. It verified the Pulse fullscreen button, landscape sizing, playing state, preservation of the same player across a Flutter back request, favourites, pause on simulated focus loss and return to results. The separate control inside the YouTube frame was enabled but was not independently tapped. The test did not use the account's live search key.

On the same phone, integration_test/listening_test.dart exercised the demo catalog, seeking, tab changes, pause and resume, automatic track transition, both skip directions, liking and unliking, offline save and removal and queue access. These checks use playback state and position events. They do not measure speaker output.

The installed signed APK cold-launched on the Moto G54. Android reported a successful start and the Pulse activity remained in the foreground after five seconds.

The locally signed APK and Android App Bundle passed signature verification. The signed APK used the prior release certificate. ADB updated the existing Moto G54 installation in place and Android reported version 1.2.1, build 4. The isolated test package was removed. All six bundled MP3s in the APK and AAB match the project files byte for byte.
