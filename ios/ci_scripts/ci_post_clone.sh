#!/bin/sh

# Hata oluşursa betiği durdur
set -e

# Basit hata izi: hangi satırda koptuğunu loglar.
trap 'echo "[CI] ❌ Failed at line $LINENO"' ERR

# Repo kökünü güvenli şekilde belirle.
if [ -n "$CI_PRIMARY_REPOSITORY_PATH" ]; then
    REPO_ROOT="$CI_PRIMARY_REPOSITORY_PATH"
else
    REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
fi

echo "[CI] --- Step 1: Setting up Flutter ---"
FLUTTER_ROOT="$HOME/flutter"
if [ ! -d "$FLUTTER_ROOT" ]; then
    git clone https://github.com/flutter/flutter.git -b stable "$FLUTTER_ROOT"
fi
export PATH="$PATH:$FLUTTER_ROOT/bin"

flutter precache --ios

cd "$REPO_ROOT"

echo "[CI] --- Step 2: Checking Environment Variables ---"
echo "[CI] AR_GEOSPATIAL_API_KEY set? : ${AR_GEOSPATIAL_API_KEY:+yes}"
echo "[CI] BASE_URL set?             : ${BASE_URL:+yes}"
echo "[CI] GOOGLE_STT_API_KEY set?   : ${GOOGLE_CLOUD_STT_API_KEY:+yes}"
echo "[CI] LATEST_GEMINI_TTS_API_KEY set? : ${LATEST_GEMINI_TTS_API_KEY:+yes}"
echo "[CI] STADIA_MAPS_API_KEY set?  : ${STADIA_MAPS_API_KEY:+yes}"
echo "[CI] SUPABASE_ANON_KEY set?    : ${SUPABASE_ANON_KEY:+yes}"
echo "[CI] SUPABASE_URL set?         : ${SUPABASE_URL:+yes}"

# pubspec.yaml may declare assets/keys/ — ensure the directory exists.
mkdir -p assets/keys

echo "[CI] --- Step 3: Injecting API Keys & URLs ---"
APP_ENV_PATH="lib/core/config/app_env.dart"

if [ -f "$APP_ENV_PATH" ]; then
    sed -i '' "s|SUPABASE_URL_PLACEHOLDER|$SUPABASE_URL|g" "$APP_ENV_PATH" && echo "[CI] ✅ URL Injected (SUPABASE_URL_PLACEHOLDER)"
    sed -i '' "s|SUPABASE_ANON_KEY_PLACEHOLDER|$SUPABASE_ANON_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ Anon Key Injected (SUPABASE_ANON_KEY_PLACEHOLDER)"
    sed -i '' "s|BASE_URL_PLACEHOLDER|$BASE_URL|g" "$APP_ENV_PATH" && echo "[CI] ✅ BASE_URL Injected (BASE_URL_PLACEHOLDER)"
    sed -i '' "s|STT_KEY_PLACEHOLDER|$GOOGLE_CLOUD_STT_API_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ STT Key Injected (STT_KEY_PLACEHOLDER)"
    sed -i '' "s|LATEST_GEMINI_TTS_API_KEY_PLACEHOLDER|$LATEST_GEMINI_TTS_API_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ Gemini TTS key injected (LATEST_GEMINI_TTS_API_KEY → app_env)"
    sed -i '' "s|STADIA_KEY_PLACEHOLDER|$STADIA_MAPS_API_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ Stadia Key Injected (STADIA_KEY_PLACEHOLDER)"
    sed -i '' "s|AR_GEOSPATIAL_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ AR Geospatial Key Injected (AR_GEOSPATIAL_PLACEHOLDER)"
    sed -i '' "s|PLACES_KEY_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ Places Key Injected (PLACES_KEY_PLACEHOLDER)"
    sed -i '' "s|ROUTES_KEY_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ Routes Key Injected (ROUTES_KEY_PLACEHOLDER)"

    sed -i '' "s|AR_GEOSPATIAL_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" ios/Runner/ARPlatformView.swift && echo "[CI] ✅ ARPlatformView.swift updated"
    sed -i '' "s|AR_GEOSPATIAL_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" ios/Runner/AppDelegate.swift && echo "[CI] ✅ AppDelegate.swift updated"

    echo "[CI] ✅ Dart app_env + Swift AR placeholders updated."
else
    echo "[CI] ❌ app_env.dart NOT FOUND at $APP_ENV_PATH"
    exit 1
fi

echo "[CI] --- Step 4: Installing Dependencies ---"
flutter pub get

cd ios

if [ ! -f "Podfile" ]; then
    echo "[CI] ❌ Podfile not found"
    exit 1
fi

if ! pod install; then
    echo "[CI] ⚠️ pod install failed, retrying with --repo-update..."
    if ! pod install --repo-update; then
        echo "[CI] ❌ pod install failed after --repo-update retry. Aborting."
        exit 1
    fi
fi

# [CP] Check Pods Manifest.lock build phase diffs Podfile.lock against
# Pods/Manifest.lock. Always sync them to prevent PhaseScriptExecution failure.
if [ -f "Podfile.lock" ]; then
    mkdir -p Pods
    cp "Podfile.lock" "Pods/Manifest.lock"
    echo "[CI] ✅ Synced Pods/Manifest.lock with Podfile.lock"
fi

# Verify xcode_backend.sh is reachable for the Xcode Run Script build phase.
if [ ! -f "Flutter/Generated.xcconfig" ]; then
    echo "[CI] ❌ Flutter/Generated.xcconfig missing after flutter pub get"
    exit 1
fi
FLUTTER_ROOT_VAL="$(grep '^FLUTTER_ROOT=' "Flutter/Generated.xcconfig" | cut -d= -f2-)"
echo "[CI] ✅ FLUTTER_ROOT = $FLUTTER_ROOT_VAL"
if [ ! -d "$FLUTTER_ROOT_VAL" ]; then
    echo "[CI] ❌ FLUTTER_ROOT path does not exist: $FLUTTER_ROOT_VAL"
    exit 1
fi
if [ ! -f "$FLUTTER_ROOT_VAL/packages/flutter_tools/bin/xcode_backend.sh" ]; then
    echo "[CI] ❌ xcode_backend.sh not found under FLUTTER_ROOT"
    exit 1
fi
echo "[CI] ✅ xcode_backend.sh is present"

echo "[CI] --- Post-Clone Script Completed Successfully! ---"
