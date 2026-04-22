# A.C.T.I.V.E

Adaptive Context-aware Travel Intelligent Virtual Explorer — a Flutter application with Google Maps navigation, AR experiences, and AI companion features.

## Getting Started

### Prerequisites

- Flutter SDK 3.9+
- A Google Cloud project with billing enabled
- A Supabase project for profile auth and cloud sync

### Google Maps API Setup

This project uses Google Maps on Android, iOS, and Web. You need API keys from the [Google Cloud Console](https://console.cloud.google.com/).

#### 1. Enable Required APIs

In your Google Cloud project, enable these APIs:

| API | Platform / Purpose |
|-----|--------------------|
| **Maps SDK for Android** | Android map rendering |
| **Maps SDK for iOS** | iOS map rendering |
| **Maps JavaScript API** | Web map rendering |
| **Routes API** | In-app routing (directions, polylines, ETA) |

#### 2. API keys (one per platform)

Use **one key per platform**, with **both** the Maps SDK for that platform **and** the Routes API enabled on that key.

**Android**

- Put `GOOGLE_MAPS_ANDROID_API_KEY` in the project root `.env`. Gradle injects it into `AndroidManifest.xml` when you build. The same value is used for Routes API calls from Dart on Android.

**iOS**

- Put `GOOGLE_MAPS_IOS_API_KEY` in `.env` for Routes API calls from Dart on iOS.
- The native Maps SDK reads the key from build settings: run **`dart run tool/sync_ios_env.dart`** from the project root before building/running on iOS (or after changing the iOS key). That writes `ios/Flutter/Secrets.xcconfig`, which Xcode merges via `Debug.xcconfig` / `Release.xcconfig`. `Secrets.xcconfig` is gitignored; see `ios/Flutter/Secrets.xcconfig.example`.

**Web**

- Put `WEB_MAPS_API_KEY` in `.env`. The app injects the Maps JavaScript API script at startup (nothing to edit in `web/index.html`). The same value is used for Routes API calls from Dart on web.

### Local API keys (`.env`)

1. Copy `.env.example` to `.env` in the project root.
2. Set `GOOGLE_MAPS_ANDROID_API_KEY`, `GOOGLE_MAPS_IOS_API_KEY`, and `WEB_MAPS_API_KEY` as above.
3. Optional legacy fallback: `ROUTES_API_KEY` is used only if the platform-specific key for the current platform is empty.

### Supabase setup (`.env`)

Add these values to `.env` for profile auth and cloud sync:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`

The profile feature uses Supabase Auth plus a `profiles` table with `id` and `profile_data` columns.

`.env` is gitignored. Flutter loads it via `flutter_dotenv` (listed under `assets` in `pubspec.yaml`). Android Gradle reads the same file when building.

You can still pass Dart defines instead of or to override empty `.env` values, for example:

- `--dart-define=GOOGLE_MAPS_ANDROID_API_KEY=...`
- `--dart-define=GOOGLE_MAPS_IOS_API_KEY=...`
- `--dart-define=WEB_MAPS_API_KEY=...`
- `--dart-define=ROUTES_API_KEY=...` (legacy)

If you use CI/CD, create `.env` from secrets in the job (and run `dart run tool/sync_ios_env.dart` before iOS builds), or use `--dart-define`. Never commit real keys.

### In-App Routing (Routes API)

The app computes walking routes between the user's location and a selected POI, drawing the route on the map with distance, duration, and ETA.

#### Architecture

The routing layer lives under `lib/features/navigation/data/services/`:

| Class | Purpose |
|-------|---------|
| `RoutingService` | Abstract contract |
| `ProxyRoutingService` | **Production** — calls your backend, which holds the Google API key server-side |
| `DevRoutingService` | **Dev only** — calls Google Routes API directly from the Flutter client |

**Production apps must use `ProxyRoutingService`.** The direct-call mode exposes your API key in client network traffic and app binaries.

#### Routes API key resolution

Keys are resolved in `lib/core/config/app_env.dart` (`resolveRoutesApiKey`) and passed to `DevRoutingService` from `lib/core/di/service_locator.dart`, using the platform-specific variable for Android / iOS / web.

#### Backend proxy contract

Your backend should expose `POST /api/routes` accepting:

```json
{ "originLat": 40.758, "originLng": -73.985, "destLat": 40.782, "destLng": -73.965 }
```

And returning:

```json
{ "encodedPolyline": "...", "distanceMeters": 3200, "durationSeconds": 2400 }
```

Switch to proxy mode by uncommenting the `ProxyRoutingService` registration in `service_locator.dart`.

### Running the App

```bash
flutter pub get

# Copy .env.example to .env and fill in keys (see above).

# iOS: sync native Maps key from .env before building
dart run tool/sync_ios_env.dart

flutter run -d android
flutter run -d ios
flutter run -d chrome
```

## Project Structure

This project follows Clean Architecture with feature-based organization. See `lib/` for the full source tree.

## Resources

- [Flutter documentation](https://docs.flutter.dev/)
- [Google Maps Flutter plugin](https://pub.dev/packages/google_maps_flutter)
- [Google Cloud Console](https://console.cloud.google.com/)

## To run on IOS

The person pulling the repository
1. copies the ios/Flutter/LocalSigning.example.xcconfig file
2. renames it LocalSigning.xcconfig
3. enters their Team ID and bundle ID
4. selects their Apple account in Xcode
5. and retrieves the build

They don't do this with every pull. They do it only once.