# Pulse Music

Flutter music player for Android. This development release opens in guest mode without credentials. Tap **Continue as guest**, then tap a track under **Made for you**. Tap the mini-player to open playback controls. Long-press a song for playlist, download and queue actions. Use the plus button in **Your Library** to create a playlist. Your avatar opens settings.

The source archive includes Android emulator screenshots of [Home](docs/screenshots/home.png), the [player](docs/screenshots/player.png) and [lock screen](docs/screenshots/lock.png).

## Installation

Use the signed APK from the delivery folder to sideload. The AAB is for distribution tooling and cannot be installed directly.

```sh
adb devices
adb install -r Pulse-Music.apk
adb shell am start -n com.pulsemusic.app/.MainActivity
```

Android 7.0 or later is required. Android only accepts updates signed with the same key. A locally signed APK cannot upgrade a debug build. Preserve any data you need before removing a differently signed install.

## Build locally

Use a local disk with regular file locking. This project was developed with Flutter stable 3.50.4, Dart 3.14.4, Java 21, Android platform 36, NDK 28.2.13676358 and an API 36 emulator. Install the SDK platform, command-line tools and platform tools. Set ANDROID_HOME and JAVA_HOME for the current shell. On Windows, run the Windows Flutter SDK from PowerShell or cmd. The project disables incremental Kotlin compilation for cross-volume Windows builds.

```sh
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter run
```

For a fresh Android test device with no account, run the guest integration test. It interacts with local playback and modifies guest likes and downloads. Use a separate emulator for this test.

```sh
flutter test integration_test/listening_test.dart -d emulator-5554
```

## YouTube playback in version 1.2

This optional integration works independently of Supabase. The APK, bundle and source archive contain no personal YouTube key. On a new device go to **Profile → YouTube discovery**, enter your own YouTube Data API v3 key and save. Replace a key or disconnect it there. The device stores it using flutter_secure_storage, separate from Pulse accounts. Disconnect before sharing the device. A one-time ADB import for local installation uses the app-specific files directory and removes its input immediately after reading. Never put a key in Git, Dart defines or the APK.

- Home provides a regional music chart, recent songs and long-form podcast results. The trending feed requests YouTube’s most popular Music chart using the device country or IN as a fallback. The other two lists show a filtered selection of recent uploads ordered by views. These lists do not measure listener counts. **Your most played** uses Pulse playback starts on this device per library and appears after a repeat listen.
- Search offers Songs, Podcasts and Pulse only. Online queries start after two characters and 800 ms of inactivity. Pulse only keeps the search within the configured catalog. The app filters common movie, trailer and teaser terms and uses YouTube category, title and duration metadata. Classification can miss ambiguous titles or exclude relevant songs.
- Tap a song, podcast or chart entry to open the official visible YouTube player inside Pulse. If playback needs a second gesture, tap the play button inside the video. Use its controls for play, pause and seeking. Tap **Full screen** in the top right of the YouTube header for landscape playback. Press Android Back once to return to the queue, then again to leave the player. Previous and next move through the results. Drag the handles to reorder the queue and use the close button to remove upcoming items.
- Heart an item to favourite it. Use the playlist button or long-press a result to create a YouTube playlist or change membership. Find saved lists in **Your Library → YouTube**. Pulse stores IDs and playlist names for each local profile and refreshes metadata on open. These lists do not change your YouTube account.
- Playback uses Android WebView with the app ID as its referring origin. Keep Android System WebView up to date. The player needs a network connection and remains visible above the queue. Leaving the screen or backgrounding the app pauses playback. Embedding can be unavailable due to regional, account or owner restrictions. Choose another result if the video cannot play. Pulse never extracts or downloads YouTube audio. Background playback and offline listening apply only to eligible Pulse tracks.
- Google receives online queries, a country code and requests from the YouTube player when opened. Chart and search metadata is held in memory for reuse for 30 and 5 minutes respectively. Clearing search history clears the request cache. Search results and availability depend on regional rights, network connectivity and API quota.
- Enable only YouTube Data API v3 for the key. For Android application restrictions use `com.pulsemusic.app` and the signing certificate SHA-1 from `apksigner verify --print-certs`. The isolated debug package uses `com.pulsemusic.app.fullscreenqa`. For a debug build or a different signing certificate, supply `--dart-define=ANDROID_CERT_SHA1=HEX_WITHOUT_COLONS` when building. The certificate hash is public. Restrict and rotate exposed keys. For a shared production service keep its credential on a backend with user authorization and rate limits.
- See [YouTube Terms of Service](https://www.youtube.com/t/terms), [Google Privacy Policy](https://policies.google.com/privacy) and [YouTube API developer policies](https://developers.google.com/youtube/terms/developer-policies).

## Supabase

1. Create a separate Supabase project for development. Apply `supabase/migrations/202612250001_pulse.sql` once via the SQL editor or Supabase migrations. It creates all eleven tables, auth profile trigger, indexes, role grants, RLS, playlist transaction and storage buckets. The public catalog is readable by guests. Only administrative users should ingest media. Private user data is keyed to auth.uid().
2. Enable email authentication and email confirmation. Allow `com.pulsemusic.app://auth` as an Auth redirect URL. Configure mail delivery. For optional Google sign-in, enable Google in Supabase and add the Supabase provider callback to your OAuth client. Only set ENABLE_GOOGLE true after that setup.
3. Copy `config.example.json` to the ignored `config.json`. Enter the project HTTPS URL and **publishable** key. Do not use a service-role key or secrets. Dart defines can be recovered from the app.
4. Supply your authorized catalog before switching from the bundled repository. Run the app with the config file.

```sh
flutter run --dart-define-from-file=config.json
```

Omitting either value selects the local demo. With a configured server, guests use its public catalog and store their library locally. Signed-in users also synchronize changes to Supabase. Auth sessions use the Supabase Flutter SDK. Local library, preferences and queue are scoped to guest or account. A sync error leaves local changes on the device. A later cloud refresh can replace them. There is no multi-device conflict resolution.

### Catalog and demo seed

`supabase/seed.sql` seeds only artist and album metadata. It publishes no audio. For the complete optional demo on a disposable project, upload the files in `assets/images/` under `pulse-art/demo/` and the six MP3s in `assets/demo_audio/` under `pulse-media/demo/`. Retain the filenames. Set the MP3 content type to audio/mpeg. Generate the catalog SQL with the project origin (no trailing slash), review it, then run it in the SQL editor.

```sh
dart tool/seed_catalog.dart https://PROJECT.supabase.co > demo.sql
```

Test `supabase/tests/ownership.sql` only in an isolated test database with the seed. It creates temporary test accounts in a transaction and rolls back. Live Auth and Storage integrations need separate verification.

- Use only HTTPS streams that the listener is entitled to access. The current buckets are public and suitable only for assets cleared for public hosting. Uploaded covers and profile pictures are public by URL. Never upload confidential images.
- Use integer duration in seconds, track_number for album order and popularity for catalog ordering. Use an optional low_url for Data saver. Songs must have is_active true to be discoverable. A public curated playlist can have a null user_id.
- Lyrics are a JSON object keyed by elapsed milliseconds, with licensed text as each value. Empty objects display the unavailable state. The bundled tracks are instrumental.
- Only mark downloadable true for music licensed for permanent local copies. Downloads require direct HTTPS MP3 responses with content length and no redirects, at most 50 MiB. The app checks space, writes into app-private support storage and renames completed files. Downloads run while the process is alive. This is not DRM or a time-limited licensing system. For subscription content, add a private entitlement service and suitable protected playback before ingestion.

## Signing and packaging

The Android application ID is `com.pulsemusic.app`. Versioning comes from pubspec.yaml. Set PULSE_KEY_PROPERTIES to the absolute path of a properties file stored outside the repository. The default location is `~/.pulse-music/key.properties`. Its four keys are storeFile (relative to the properties file or absolute), storePassword, keyAlias and keyPassword. Back up signing material securely. The code never falls back to debug signing for release. Without signing material the outputs are unsigned. Choose your organization’s upload key before distribution.

```sh
flutter build apk --release
flutter build appbundle --release
apksigner verify --verbose build/app/outputs/flutter-apk/app-release.apk
jarsigner -verify build/app/outputs/bundle/release/app-release.aab
```

Add `--dart-define-from-file=config.json` to each Flutter build to use a backend. The delivered development builds use bundled media and a local signing identity. No store upload is performed.

## Structure and QA

- lib/app contains the Material 3 theme and GoRouter indexed shell. lib/shared contains the Riverpod session, common widgets and transport contract.
- lib/features/catalog contains domain types, the demo and Supabase repositories and details. The other feature folders contain authentication, discovery, search, library, profile, player and offline storage.
- The shared audio_service handler owns one just_audio player, the playback order, audio session, Android media metadata, notification actions and paused restore. Audio focus and noisy-output events use audio_session. Crossfade is unavailable in this engine.
- test covers domain logic, mapping, isolation, persistence, search and widgets. integration_test drives real Flutter plugins on Android. See PROJECT_STATUS.md for executed checks and remaining device and backend tests.

The six original instrumental excerpts were generated with Sound, split and faded with FFmpeg. Each is a separate 20-second MP3 bundled in the app under [assets/demo_audio](assets/demo_audio). The demo catalog maps files to titles in the following order.

| File | Demo track |
| --- | --- |
| 0.mp3 | Solar Flare |
| 1.mp3 | Velvet Hour |
| 2.mp3 | Day Trip |
| 3.mp3 | Still House |
| 4.mp3 | Tail Lights |
| 5.mp3 | Clementine |

The cover art and fictional artist images were generated for this demo. The app uses a custom waveform mark and Material icons. No Spotify assets, recordings or API credentials are included. Review the in-app policy text and media rights before publishing.
