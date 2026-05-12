# A.C.T.I.V.E. — Flutter Client

**Adaptive Context-aware Travel Intelligent Virtual Explorer.**
A solo-traveler companion app: Google Maps + AR + a multi-agent AI backend that knows where you are, how tired you are, what time it is, and how you usually like to walk. This repository contains the Flutter mobile client. The Python FastAPI backend lives in `active-backend/` and is documented in [`active-backend/README.md`](active-backend/README.md).

> If you are a new coding agent: also read [`active-backend/CLAUDE.md`](active-backend/CLAUDE.md) (full-stack context) and [`docs/TTS_PIPELINE.md`](docs/TTS_PIPELINE.md) before touching speech or chat code.

---

## What the app does

Each user-facing interaction goes through one pipeline:

1. **Sensing.** The app collects GPS + heading + speed (`geolocator`), step count and battery (`health` + `battery_plus`), local time, and (optionally) weather. A short conversation history is kept in-memory.
2. **Modality.** The user speaks (hold-to-talk mic), taps a building in AR, or types in the chat bar. Voice goes through **Google Cloud Speech-to-Text v1** to produce a transcript.
3. **Context Packet.** The client packs everything into a versioned JSON payload (see [`active-backend/CONTEXT_PACKET.md`](active-backend/CONTEXT_PACKET.md)) and POSTs it to `POST /v1/process` on the FastAPI backend.
4. **Backend.** A LangGraph supervisor routes the packet to one of four nodes — `companion`, `info`, `monitor`, or `safety` — backed by Claude on AWS Bedrock + Google Places + Qdrant memory. It returns `reply_text`, `tts_text`, `map_pins`, and optional `route_data` / `route_intent`.
5. **Output.** The reply renders in chat, map pins are pushed to the Google Map / AR mini-map, and `tts_text` is sent through the **Gemini 3.1 Flash TTS** chunked playback pipeline (see [`docs/TTS_PIPELINE.md`](docs/TTS_PIPELINE.md)).

Everything is feature-sliced under `lib/features/`, with cross-cutting plumbing under `lib/core/` (DI, config, theme, navigation, session).

---

## Stack

| Layer | Choice |
|---|---|
| Framework | Flutter 3.9+ / Dart 3.9 |
| State | `flutter_riverpod` 2.x |
| DI | `get_it` (service locator in `lib/core/di/service_locator.dart`) |
| HTTP | `dio` (backend) + `http` (Google REST APIs) |
| Maps | `google_maps_flutter` (native), `flutter_map` (AR mini-map, Stadia tiles) |
| Location | `geolocator`, `geocoding` |
| AR | iOS-only native (Swift, ARKit + ARCore Geospatial via `GARSession`), wired through platform channels in `lib/features/ar_experience/data/datasources/ar_native_datasource.dart` |
| Audio in (STT) | `record` + Google Cloud Speech v1 REST |
| Audio out (TTS) | Gemini 3.1 Flash TTS (Google AI Studio REST) → in-memory WAV → `just_audio` (`audio_session` for routing) |
| Auth / Profile | Supabase (`supabase_flutter`) + Firebase Auth (`google_sign_in`, `sign_in_with_apple`) |
| Local cache | `hive` (POI cache), `shared_preferences` (session ids, prefs) |
| Models | `freezed` + `json_serializable` |
| Env | `flutter_dotenv` (asset-loaded `.env`) + `--dart-define` + CI placeholder injection |

---

## Project layout

```
active/
├── lib/
│   ├── core/                 # DI, config, theme, routing, session, error
│   └── features/
│       ├── ar_experience/    # ARKit + ARCore Geospatial, POI anchoring
│       ├── auth/             # Supabase + Firebase sign-in flows
│       ├── companion/        # Backend ContextPacket / response models
│       ├── legal/            # ToS / privacy in-app pages
│       ├── main_companion/   # Chat UI + MainCompanionMessageController
│       ├── navigation/       # Routes API + SafeRoutingService
│       ├── places/           # Google Places Nearby Search
│       ├── profile/          # User profile + Supabase sync
│       └── voice/            # STT (Google Cloud) + TTS (Gemini 3.1 Flash)
├── ios/
│   ├── Runner/               # AppDelegate, ARPlatformView (Swift)
│   └── ci_scripts/           # Xcode Cloud post-clone (env + key injection)
├── android/
├── macos/, windows/, web/    # Auxiliary platform targets (AR is iOS-only)
├── docs/
│   └── TTS_PIPELINE.md       # Deep-dive on the speech pipeline
├── active-backend/           # FastAPI backend (see its own README)
└── pubspec.yaml
```

The companion message flow has one entry point — `MainCompanionMessageController.sendMessage` in `lib/features/main_companion/presentation/controllers/main_companion_message_controller.dart`. All chat surfaces (text bar, voice STT auto-send, AR tap follow-up) call it.

---

## Getting started

### Prerequisites

- Flutter SDK **3.9+**
- A Google Cloud project with billing enabled (Maps, Routes, Places, Speech-to-Text, optionally ARCore Geospatial)
- A Supabase project (Auth + a `profiles` table with `id` and `profile_data` columns)
- A Google AI Studio API key for Gemini TTS (`generativelanguage.googleapis.com`)
- (iOS) Xcode 15+; (Android) Android Studio / SDK 34+; Java 17

### 1. Install

```bash
flutter pub get
```

### 2. Configure `.env`

Copy the template and fill it in:

```bash
cp .env.example .env
```

Keys the app reads (resolved in `lib/core/config/app_env.dart`):

| Variable | Purpose |
|---|---|
| `BASE_URL` | FastAPI backend base URL (e.g. `https://api.active-study.duckdns.org`) |
| `BACKEND_API_KEY` | Optional shared secret for the backend `X-API-Key` header |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | Profile auth + cloud sync |
| `GOOGLE_MAPS_ANDROID_API_KEY` | Android native Maps SDK + Routes |
| `GOOGLE_MAPS_IOS_API_KEY` | iOS Routes / fallbacks (native SDK key is read from `Secrets.xcconfig`, see below) |
| `WEB_MAPS_API_KEY` | Web Maps JS API + Routes |
| `AR_GEOSPATIAL_API_KEY` | ARCore Geospatial (also used as Places/Routes fallback) |
| `PLACES_API_KEY` | Optional dedicated Places (New) key |
| `GOOGLE_CLOUD_STT_API_KEY` | Google Cloud Speech-to-Text v1 REST |
| `LATEST_GEMINI_TTS_API_KEY` | Gemini 3.1 Flash TTS (Google AI Studio) |
| `STADIA_MAPS_API_KEY` | Raster tiles for the AR mini-map |
| `ROUTES_API_KEY` | Legacy fallback (used only when the platform-specific Maps key is empty) |

`.env` is gitignored. Flutter loads it via `flutter_dotenv` (declared under `assets:` in `pubspec.yaml`). Android Gradle also reads it to inject `GOOGLE_MAPS_ANDROID_API_KEY` into the manifest. Anything in `.env` can also be passed via `--dart-define=NAME=value`.

### 3. iOS native Maps key

The iOS native Maps SDK does **not** read from `.env`. Before building on iOS:

```bash
dart run tool/sync_ios_env.dart
```

This writes `ios/Flutter/Secrets.xcconfig` from your `.env`; Xcode merges it via `Debug.xcconfig` / `Release.xcconfig`. `Secrets.xcconfig` is gitignored; see `ios/Flutter/Secrets.xcconfig.example`.

### 4. iOS signing (one-time per machine)

After cloning, for iOS:

1. Copy `ios/Flutter/LocalSigning.example.xcconfig` → `ios/Flutter/LocalSigning.xcconfig`.
2. Fill in your Team ID and bundle identifier.
3. Select your Apple account in Xcode.

You only do this once per machine, not per pull.

### 5. Run

```bash
flutter run -d ios
flutter run -d android
flutter run -d chrome
```

AR features are **iOS only** (ARKit + ARCore Geospatial via the Swift runner). On other platforms the AR layer is mocked/disabled.

---

## CI builds (Xcode Cloud)

`ios/ci_scripts/ci_post_clone.sh` is the Xcode Cloud post-clone hook. It:

1. Installs Flutter if not on `PATH`.
2. Verifies that the required env vars are set (`AR_GEOSPATIAL_API_KEY`, `BASE_URL`, `GOOGLE_CLOUD_STT_API_KEY`, `LATEST_GEMINI_TTS_API_KEY`, `STADIA_MAPS_API_KEY`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`) — failing fast if any are missing.
3. Materializes `assets/keys/gcp_credentials.json` from `$GCP_SERVICE_ACCOUNT_JSON` (or writes `{}` as a placeholder so the asset bundler doesn't fail).
4. Generates `.env` on disk so `flutter_dotenv` can load it from the asset bundle.
5. `sed`-injects every `*_PLACEHOLDER` token in `lib/core/config/app_env.dart` (Supabase, base URL, STT, Gemini TTS, Stadia, AR Geospatial, Places, Routes) and `ios/Runner/ARPlatformView.swift` / `AppDelegate.swift` with the real CI environment values.
6. Runs `flutter pub get`, `pod install` (with a `--repo-update` retry on failure), and prepares writable output directories.

If you add a new placeholder to `app_env.dart`, also add a matching `sed` line and the env-var check.

---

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

---

## Voice + TTS

- **Speech-to-Text** lives in `lib/features/voice/data/datasources/google_cloud_stt_datasource.dart`. The hold-to-talk button (`HoldToTalkButton`) opens the mic on `onTapDown` (synchronous gesture, required by Chrome's `getUserMedia`), buffers PCM16 on native or `webm/opus` on web, and POSTs to Google Cloud Speech v1 on release.
- **Text-to-Speech** is a chunked Gemini 3.1 Flash TTS pipeline that minimizes time-to-first-audio. See [`docs/TTS_PIPELINE.md`](docs/TTS_PIPELINE.md) for the full design (chunking, parallel synthesis, `ConcatenatingAudioSource` playback, `AudioSession` config, mute via volume).

---

## Backend

The Flutter client is one half of A.C.T.I.V.E. The other half is the FastAPI / LangGraph / Bedrock service in [`active-backend/`](active-backend/). For the full stack picture (LangGraph supervisor, four agent nodes, safety scoring, Qdrant memory) read [`active-backend/CLAUDE.md`](active-backend/CLAUDE.md) — that file is the authoritative agent-onboarding doc for the whole project.

---

## Resources

- [Flutter documentation](https://docs.flutter.dev/)
- [Google Maps Flutter plugin](https://pub.dev/packages/google_maps_flutter)
- [Google Cloud Console](https://console.cloud.google.com/)
- [Gemini API — speech generation](https://ai.google.dev/gemini-api/docs/speech-generation)
- [ARCore Geospatial API](https://developers.google.com/ar/develop/geospatial)
