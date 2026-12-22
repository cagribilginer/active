# ACTIVE

**Adaptive Context-aware Travel Intelligent Virtual Explorer**

An AR travel companion for people exploring a city on their own. Point the phone at a street and place cards appear on the real buildings. Ask about one by voice or text and an AI companion answers, knowing where you are, what time it is and how far you have already walked.

<img src="docs/images/screens.jpg" width="100%" alt="Three ACTIVE screens: chat with the companion, an AR card on a real restaurant, and a walking route on the map">

## What it does

- **AR places.** Cards are anchored to real coordinates with ARKit and the ARCore Geospatial API. On iPhones with LiDAR, scene depth fades a card when something real stands in front of it.
- **A companion that knows the context.** Each message carries location, heading, speed, step count, battery, local time and the recent conversation.
- **Voice both ways.** Hold to talk, then hear the answer while the rest of it is still being generated.
- **Safer walking routes.** The backend can score routes for safety before suggesting one.

## How it works

```mermaid
flowchart LR
    A[Voice, text or a tap in AR] --> B[Flutter app]
    B -->|context packet| C[FastAPI backend]
    C --> D{Supervisor}
    D --> E[Companion]
    D --> F[Info]
    D --> G[Monitor]
    D --> H[Safety]
    C -->|reply, map pins, route| B
```

The app sends one JSON [context packet](active-backend/CONTEXT_PACKET.md) per message. A LangGraph supervisor on the backend passes it to one of four agents, which use Claude on AWS Bedrock, Google Places and a Qdrant memory of earlier conversations. The app then speaks the reply and draws the pins or route on the map and in AR.

| Part | Built with |
|---|---|
| App | Flutter, Riverpod, Google Maps |
| AR | Swift, ARKit, ARCore Geospatial (iOS only) |
| Voice | Google Cloud Speech-to-Text, Gemini text-to-speech |
| Backend | Python, FastAPI, LangGraph, Claude on AWS Bedrock |
| Data and sign-in | Supabase, Firebase Auth, Redis, Qdrant |

## Team

| | Worked mostly on |
|---|---|
| [@cagribilginer](https://github.com/cagribilginer) | Native AR layer in Swift, LiDAR occlusion, AR mini map, places, main screen |
| [@mtunaswe](https://github.com/mtunaswe) | Backend, AI agents and memory, route planning, deployment |
| [@BYILDIZ21](https://github.com/BYILDIZ21) | Sign-in and profile, voice, camera and power saving |
| [@03cenaz](https://github.com/03cenaz) | First version of the AI backend, profile tab, AR-first main screen |

## Project status

The last changes are from May 2026. The hosted backend may be offline, so run your own copy to try the app. You also need your own API keys.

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
│   ├── CLIENT_NOTES.md       # CI builds, routing and voice details
│   ├── TTS_PIPELINE.md       # Deep-dive on the speech pipeline
│   ├── notes/                # Fix and test notes from development
│   └── ops/                  # Backend deployment notes
├── active-backend/           # FastAPI backend (see its own README)
└── pubspec.yaml
```

## Running it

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
| `BASE_URL` | FastAPI backend base URL (e.g. `https://your-backend.example.com`) |
| `BACKEND_API_KEY` | Optional shared secret for the backend `X-API-Key` header |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | Profile auth + cloud sync |
| `AR_GEOSPATIAL_API_KEY` | Shared frontend Google key for ARCore, native Maps/Maps JS, Routes, and Places |
| `GOOGLE_CLOUD_STT_API_KEY` | Google Cloud Speech-to-Text v2 REST (Chirp 2) |
| `GOOGLE_CLOUD_PROJECT_ID` | GCP project that owns the STT key — required by the v2 endpoint URL |
| `LATEST_GEMINI_TTS_API_KEY` | Gemini 3.1 Flash TTS (Google AI Studio) |
| `STADIA_MAPS_API_KEY` | Raster tiles for the AR mini-map |

`.env` is gitignored. Flutter loads it via `flutter_dotenv` (declared under `assets:` in `pubspec.yaml`). Android Gradle also reads it to inject `AR_GEOSPATIAL_API_KEY` into the native Google Maps manifest entry. Anything in `.env` can also be passed via `--dart-define=NAME=value` for Dart-only consumers.

### 3. iOS native Maps key

iOS native Maps and GARSession read `AR_GEOSPATIAL_API_KEY` from the bundled `.env`. In CI, `ios/ci_scripts/ci_post_clone.sh` injects the same value into the Swift placeholders before archive.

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

## More documentation

- [Backend README](active-backend/README.md): setup, environment variables and tests
- [Client notes](docs/CLIENT_NOTES.md): CI builds, routing, voice and message flow
- [Speech pipeline](docs/TTS_PIPELINE.md): how replies are split, generated and played
- [Development notes](docs/notes): camera and power saver fixes, with their test steps
- [CLAUDE.md](active-backend/CLAUDE.md): full project context for coding agents
