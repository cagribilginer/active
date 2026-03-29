# A.C.T.I.V.E

Adaptive Context-aware Travel Intelligent Virtual Explorer — a Flutter application with Google Maps navigation, AR experiences, and AI companion features.

## Getting Started

### Prerequisites

- Flutter SDK 3.9+
- A Google Cloud project with billing enabled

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

#### 2. Create and Restrict API Keys

Create separate API keys for each platform with the following restrictions:

**Android key**
- Restriction type: Android apps
- Add your package name: `com.example.active`
- Add your SHA-1 certificate fingerprint (get it with `./gradlew signingReport` in the `android/` directory)
- For secure local development, you can keep `YOUR_ANDROID_API_KEY` placeholder in manifest and let the Android helper script inject your real key temporarily for each run.
- Place the key in `android/app/src/main/AndroidManifest.xml`:
  ```xml
  <meta-data
      android:name="com.google.android.geo.API_KEY"
      android:value="YOUR_ANDROID_API_KEY" />
  ```

**iOS key**
- Restriction type: iOS apps
- Add your bundle ID: `com.example.active`
- Place the key in `ios/Runner/AppDelegate.swift`:
  ```swift
  GMSServices.provideAPIKey("YOUR_IOS_API_KEY")
  ```

**Web key**
- Restriction type: HTTP referrers
- Add allowed referrers:
  - `http://localhost:55059/*` (local development with fixed port)
  - `http://127.0.0.1:55059/*` (some browsers/tools use loopback)
  - `https://your-production-domain.com/*` (production)
- Place the key in `web/index.html`:
  ```html
  <script src="https://maps.googleapis.com/maps/api/js?key=YOUR_WEB_API_KEY"></script>
  ```

### Secure Web Key Workflow (Recommended)

Do not commit a real web key to Git. Keep `YOUR_WEB_API_KEY` in `web/index.html` and inject your real key only for local runs.

PowerShell (Windows, recommended):

```powershell
# Prompts once, injects web key, passes ROUTES_API_KEY, and restores placeholder automatically
./scripts/run_web_with_maps_key.ps1
```

Optional (pass key without prompt):

```powershell
./scripts/run_web_with_maps_key.ps1 -ApiKey "YOUR_REAL_WEB_KEY"
```

Optional (use a different key just for Routes API):

```powershell
./scripts/run_web_with_maps_key.ps1 -ApiKey "YOUR_WEB_KEY" -RoutesApiKey "YOUR_ROUTES_KEY"
```

Optional (custom port):

```powershell
./scripts/run_web_with_maps_key.ps1 -Port 55059
```

Manual fallback:

```powershell
# 1) Store key in session env var
$env:GOOGLE_MAPS_WEB_API_KEY="YOUR_REAL_WEB_KEY"

# 2) Inject key into web/index.html for local run
(Get-Content web/index.html) -replace 'YOUR_WEB_API_KEY', $env:GOOGLE_MAPS_WEB_API_KEY | Set-Content web/index.html

# 3) Run with a fixed port (matches referrer restriction)
flutter run -d chrome --web-port 55059

# 4) After testing, restore placeholder before commit
git restore web/index.html
```

If you use CI/CD, inject the web key in pipeline steps (from secret storage) and never store it in source control.

### Secure Android Routing Key Workflow (Recommended)

Use the helper script below to run Android with prompted keys (single command).
It temporarily injects the Android Maps key into manifest, runs Flutter, then restores the placeholder.

PowerShell (Windows):

```powershell
# Prompts for ROUTES_API_KEY and Android Maps key,
# launches emulator if needed, runs Flutter, then restores manifest placeholder
./scripts/run_android_with_routes_key.ps1
```

Optional (explicit emulator id):

```powershell
./scripts/run_android_with_routes_key.ps1 -EmulatorId "Pixel_9_Pro"
```

Optional (reuse one key for both prompts):

```powershell
./scripts/run_android_with_routes_key.ps1 -RoutesApiKey "YOUR_KEY" -AndroidMapsApiKey "YOUR_KEY"
```

Optional (skip launch if device is already running):

```powershell
./scripts/run_android_with_routes_key.ps1 -SkipLaunch
```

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

#### Routes API key setup

The Routes API key is injected at build time via a Dart define:

```bash
# Android / iOS
flutter run --dart-define=ROUTES_API_KEY=YOUR_ROUTES_KEY

# Web (with maps key injection)
flutter run -d chrome --web-port 55059 --dart-define=ROUTES_API_KEY=YOUR_ROUTES_KEY
```

If you use the helper script above, you do not need to manually pass `--dart-define=ROUTES_API_KEY=...` for web.

The key is read in `lib/core/di/service_locator.dart` using `String.fromEnvironment('ROUTES_API_KEY')`.

For production, restrict this key:
- **API restriction**: Routes API only
- **Application restriction**: Android (package + SHA-1), iOS (bundle ID), or IP-restricted for your backend server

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
# Install dependencies
flutter pub get

# Run on Android (with routing)
./scripts/run_android_with_routes_key.ps1

# Run on iOS (with routing)
flutter run -d ios --dart-define=ROUTES_API_KEY=YOUR_ROUTES_KEY

# Run on Web (with routing + maps key injection)
./scripts/run_web_with_maps_key.ps1
```

## Project Structure

This project follows Clean Architecture with feature-based organization. See `lib/` for the full source tree.

## Resources

- [Flutter documentation](https://docs.flutter.dev/)
- [Google Maps Flutter plugin](https://pub.dev/packages/google_maps_flutter)
- [Google Cloud Console](https://console.cloud.google.com/)
