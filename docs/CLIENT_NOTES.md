# Client notes

Details about the Flutter client that are too long for the main [README](../README.md).

## CI builds (Xcode Cloud)

`ios/ci_scripts/ci_post_clone.sh` is the Xcode Cloud post-clone hook. It:

1. Installs Flutter if not on `PATH`.
2. Verifies that the required env vars are set (`AR_GEOSPATIAL_API_KEY`, `BASE_URL`, `GOOGLE_CLOUD_STT_API_KEY`, `LATEST_GEMINI_TTS_API_KEY`, `STADIA_MAPS_API_KEY`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`) — failing fast if any are missing.
3. Materializes `assets/keys/gcp_credentials.json` from `$GCP_SERVICE_ACCOUNT_JSON` (or writes `{}` as a placeholder so the asset bundler doesn't fail).
4. Generates `.env` on disk so `flutter_dotenv` can load it from the asset bundle.
5. `sed`-injects every `*_PLACEHOLDER` token in `lib/core/config/app_env.dart` (Supabase, base URL, STT, Gemini TTS, Stadia, AR Geospatial, Places, Routes) and `ios/Runner/ARPlatformView.swift` / `AppDelegate.swift` with the real CI environment values.
6. Runs `flutter pub get`, `pod install` (with a `--repo-update` retry on failure), and prepares writable output directories.

If you add a new placeholder to `app_env.dart`, also add a matching `sed` line and the env-var check.

## Routing service

Routes between the user and a POI are computed via Google's Routes API. The routing layer lives under `lib/features/navigation/data/services/`:

| Class | Purpose |
|---|---|
| `RoutingService` | Abstract contract |
| `DevRoutingService` | **Dev only** — calls Google Routes API directly from Dart (keys leak through client traffic) |
| `ProxyRoutingService` | **Production** — calls your backend (keys held server-side) |
| `SafeRoutingService` | Talks to FastAPI `/v1/navigate` for **safety-scored** routes (uses Bedrock SafetyAgent server-side) |

Default registration in `lib/core/di/service_locator.dart` is `DevRoutingService`. Switch to `ProxyRoutingService` for production builds.

The chat companion also has a per-user toggle (`preferences.safety_routing`) that, when off, suppresses backend route scoring entirely — the client then draws a plain Google route via `RoutingService`. See `main_companion_message_controller.dart` for the contract.

## Voice + TTS

- **Speech-to-Text** lives in `lib/features/voice/data/datasources/google_cloud_stt_datasource.dart`. The hold-to-talk button (`HoldToTalkButton`) opens the mic on `onTapDown` (synchronous gesture, required by Chrome's `getUserMedia`), buffers PCM16 on native or `webm/opus` on web, and POSTs to **Google Cloud Speech v2** (Chirp 2, `auto` language detection) on release. Chirp 2 supports Turkish, English, and TR/EN code-switching without any per-user language configuration.
- **Text-to-Speech** is a chunked Gemini 3.1 Flash TTS pipeline that minimizes time-to-first-audio. See [`TTS_PIPELINE.md`](TTS_PIPELINE.md) for the full design (chunking, parallel synthesis, `ConcatenatingAudioSource` playback, `AudioSession` config, mute via volume).

## Message flow

The companion message flow has one entry point — `MainCompanionMessageController.sendMessage` in `lib/features/main_companion/presentation/controllers/main_companion_message_controller.dart`. All chat surfaces (text bar, voice STT auto-send, AR tap follow-up) call it.
