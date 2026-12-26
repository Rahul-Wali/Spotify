# Android release checklist

Use a disposable guest profile for the automated test. The integration test expects the local demo catalog and changes likes and downloads. Run it on a test device with a clean install. Do not remove an existing user's data to make it pass.

## Automated checks

- `flutter analyze` and `flutter test` check the Dart app, compact phone navigation, error states, queue semantics, data persistence, HTTP mapping, rejected authentication and account isolation.
- `flutter test integration_test/listening_test.dart -d DEVICE_ID` exercises the Android plugins. Rebuild with `flutter build apk --release` after running integration tests. Allow the normal dependency refresh to remove the test plugin from the release registrant.
- To exercise a release build on a dedicated API 36 emulator, start **Solar Flare** under **Made for you** with autoplay on, repeat off and shuffle off. Within the first few seconds run `bash tool/check_media.sh emulator-5554` from a shell with adb available. The script sends the app to the background, turns off the test screen, waits for **Velvet Hour**, checks Android's media session, pauses and resumes, and wakes the emulator. Use a swipe-only lock. This checks Android's reported playback state. Verify audible output separately on hardware.
- Apply the migration and seed to an isolated Supabase test project and run `supabase/tests/ownership.sql`. It rolls back after verifying private profile and playlist access, likes and catalog writes.
- Verify APK signatures with apksigner and AAB signatures with jarsigner. Compare signers with the intended upload certificate. The local release key is for development.

## Device acceptance

1. Install the release APK, continue as guest, play Solar Flare, open the player and seek. Check displayed times and album art. Try shuffle and all three repeat modes.
2. Press Home while playing. Verify a media notification with the current track and cover. Pause, play and skip using the notification, then Android’s lock-screen controls. Compare the UI and `adb shell dumpsys media_session`. Check screen-off playback past a track boundary.
3. Connect Bluetooth and wired headsets. Confirm routing and that unplugging pauses playback. Exercise an incoming call, navigation ducking and audio focus loss. Repeat on an OEM phone with battery optimization enabled.
4. Add and reorder queue items, reorder playlist tracks, like a song, save an album and follow an artist. Relaunch. Verify the library and paused queue. Remove a track, rename and delete the playlist, then verify after another restart.
5. Download authorized music, disable the network and play it through Library → Offline. Interrupt a download and check incomplete files do not appear. Check removal and storage errors. Restore the network.
6. With an isolated live Supabase instance, check signup, verification, login, forgot-password redirect, password update and Google OAuth if configured. Expire and revoke test sessions. Verify sign-out stops audio and a second account sees none of the first account’s private library, history or queue.
7. Test rapid search input, failed streams, HTTP timeouts and retry. Test large text, TalkBack, dark mode, portrait, landscape and split screen. Confirm lyrics highlight and scroll for licensed timestamped fixtures.

Record observed results separately in PROJECT_STATUS.md. Checklist entries do not imply successful execution.

## YouTube discovery checks

Use a disposable emulator profile. Leave an existing user's credentials and searches alone. Use a personal key only on a trusted device. Keep it out of screenshots, logs, fixtures and network captures.

1. Without a configured key, start the app as a guest. Verify the bundled catalog, search, playlists and playback work independently.
2. In Profile, connect a restricted YouTube Data API v3 key. Check the Home charts and switch between Trending, Songs and Podcasts. Verify long-form results, visible channel attribution and view counts. Watch for quota failures.
3. Search for an artist. Type quickly and verify only the final query runs. Search for “movie trailer” and check the unavailable state. Select Pulse only and search for Solar Flare. Tap an online item and confirm that Pulse stays in the foreground with a visible YouTube player and no download option. Try next, previous, drag to reorder, favourite and save to playlist. Return through Your Library → YouTube and confirm the list persisted. Background the app and check that YouTube stops. Check local audio separately.
4. Disconnect the key and restart. Confirm that local playback is still available. For a live deployment use only an authorized catalog. Never use a shared project key in a client build.

### Embedded player test

Run `flutter devices`, then `flutter test integration_test/youtube_test.dart -d DEVICE_ID` with the chosen Android device unlocked. Debug builds use the application ID `com.pulsemusic.app.fullscreenqa` to isolate test data from the signed app. Start with a fresh debug installation. The test taps the Pulse fullscreen button, checks the landscape frame and playing event, sends a back request and checks that the same player survives. It also exercises favourites, simulated focus loss and returning to search. The search fixture uses a spoken clip so the test can exercise the official IFrame API without a personal key. Network, YouTube embed availability and WebView support are required. Use normal Flutter dependency resolution for subsequent release builds to exclude test plugins.
