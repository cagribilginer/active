#!/bin/sh

# Hata oluşursa betiği durdur
set -e

# Basit hata izi: hangi satırda koptuğunu loglar.
trap 'echo "[CI] ❌ Failed at line $LINENO"' ERR

# Repo kökünü güvenli şekilde belirle. CI değişkeni yoksa script konumundan türet.
if [ -n "$CI_PRIMARY_REPOSITORY_PATH" ]; then
    REPO_ROOT="$CI_PRIMARY_REPOSITORY_PATH"
else
    REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
fi

# Build artifact path root:
# - Xcode Cloud'da CI_WORKSPACE kullan
# - Lokal çalışmada repo köküne düş
if [ -n "$CI_WORKSPACE" ]; then
    WORKSPACE_ROOT="$CI_WORKSPACE"
else
    WORKSPACE_ROOT="$REPO_ROOT"
fi

echo "[CI] --- Step 1: Setting up Flutter ---"
# PATH'te flutter varsa onu kullan; yoksa repo içinde yazılabilir bir alana kur.
if command -v flutter >/dev/null 2>&1; then
    FLUTTER_BIN_DIR="$(dirname "$(command -v flutter)")"
else
    FLUTTER_ROOT="$REPO_ROOT/.ci/flutter"
    if [ ! -d "$FLUTTER_ROOT" ]; then
        mkdir -p "$(dirname "$FLUTTER_ROOT")"
        git clone https://github.com/flutter/flutter.git -b stable "$FLUTTER_ROOT"
    fi
    FLUTTER_BIN_DIR="$FLUTTER_ROOT/bin"
fi
export PATH="$PATH:$FLUTTER_BIN_DIR"

flutter precache --ios

# Ana dizine dön
cd "$REPO_ROOT"

echo "[CI] --- Step 2: Checking Environment Variables ---"
# Değişkenlerin varlığını net bir raporla doğrula (değerleri loglama).
echo "Checking Variables..."
MISSING_ENV_TMP="$(mktemp)"
check_required_env() {
    VAR_NAME="$1"
    VAR_VALUE="$2"
    if [ -z "$VAR_VALUE" ]; then
        echo "❌ MISSING $VAR_NAME" | tee -a "$MISSING_ENV_TMP"
    else
        echo "✅ $VAR_NAME present"
    fi
}

check_required_env "AR_GEOSPATIAL_API_KEY" "$AR_GEOSPATIAL_API_KEY"
check_required_env "BASE_URL" "$BASE_URL"
check_required_env "GOOGLE_CLOUD_STT_API_KEY" "$GOOGLE_CLOUD_STT_API_KEY"
check_required_env "GOOGLE_TTS_API_KEY" "$GOOGLE_TTS_API_KEY"
check_required_env "STADIA_MAPS_API_KEY" "$STADIA_MAPS_API_KEY"
check_required_env "SUPABASE_ANON_KEY" "$SUPABASE_ANON_KEY"
check_required_env "SUPABASE_URL" "$SUPABASE_URL"

if [ -s "$MISSING_ENV_TMP" ]; then
    echo "[CI] ❌ Required environment variables are missing. Failing early."
    rm -f "$MISSING_ENV_TMP"
    exit 1
fi
rm -f "$MISSING_ENV_TMP"

echo "[CI] --- Step 2.5: Materializing GCP service account JSON ---"
if [ -n "$GCP_SERVICE_ACCOUNT_JSON" ]; then
    mkdir -p assets/keys
    echo "$GCP_SERVICE_ACCOUNT_JSON" > assets/keys/gcp_credentials.json
    echo "[CI] ✅ gcp_credentials.json created at assets/keys/."
else
    echo "[CI] ⚠️ GCP_SERVICE_ACCOUNT_JSON is empty!"
fi

# ... scriptin üst kısmı aynı ...

echo "[CI] --- Step 3: Injecting API Keys & URLs ---"

# Dosya yolunu değişken yapalım (Hata payını azaltır)
APP_ENV_PATH="lib/core/config/app_env.dart"

if [ -f "$APP_ENV_PATH" ]; then
    # Tek tırnak içindeki placeholder'ları Xcode Cloud değişkenleriyle değiştiriyoruz
    sed -i '' "s|SUPABASE_URL_PLACEHOLDER|$SUPABASE_URL|g" "$APP_ENV_PATH"
    sed -i '' "s|SUPABASE_ANON_PLACEHOLDER|$SUPABASE_ANON_KEY|g" "$APP_ENV_PATH"
    sed -i '' "s|BASE_URL_PLACEHOLDER|$BASE_URL|g" "$APP_ENV_PATH"
    sed -i '' "s|STT_KEY_PLACEHOLDER|$GOOGLE_CLOUD_STT_API_KEY|g" "$APP_ENV_PATH"
    sed -i '' "s|TTS_KEY_PLACEHOLDER|$GOOGLE_TTS_API_KEY|g" "$APP_ENV_PATH"
    sed -i '' "s|STADIA_KEY_PLACEHOLDER|$STADIA_MAPS_API_KEY|g" "$APP_ENV_PATH"

    # AR_GEOSPATIAL_API_KEY tek bir Google Cloud key'i; üzerinde
    # ARCore Geospatial + Routes API + Places (New) etkinleştirildiği için
    # aynı değer hem AR hem Places hem Routes placeholder'larına enjekte edilir.
    sed -i '' "s|AR_GEOSPATIAL_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" "$APP_ENV_PATH"
    sed -i '' "s|PLACES_KEY_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" "$APP_ENV_PATH"
    sed -i '' "s|ROUTES_KEY_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" "$APP_ENV_PATH"

    echo "[CI] ✅ Dart app_env placeholders updated."

    # Hızlı doğrulama: hiçbir placeholder kalmadığından emin olalım.
    if grep -nE "SUPABASE_URL_PLACEHOLDER|SUPABASE_ANON_PLACEHOLDER|BASE_URL_PLACEHOLDER|STT_KEY_PLACEHOLDER|TTS_KEY_PLACEHOLDER|STADIA_KEY_PLACEHOLDER|AR_GEOSPATIAL_PLACEHOLDER|PLACES_KEY_PLACEHOLDER|ROUTES_KEY_PLACEHOLDER" "$APP_ENV_PATH"; then
        echo "[CI] ⚠️ Above placeholders are STILL present (likely missing env vars in Xcode Cloud)."
    else
        echo "[CI] ✅ No placeholders remain in $APP_ENV_PATH."
    fi
else
    echo "[CI] ❌ app_env.dart NOT FOUND at $APP_ENV_PATH"
    exit 1 # Dosya yoksa build fail etsin ki hatayı görelim
fi

echo "[CI] --- Step 3.5: Enforcing no-signing for CI xcodebuild ---"
set_xcconfig_kv() {
    FILE_PATH="$1"
    KEY="$2"
    VALUE="$3"
    if [ -f "$FILE_PATH" ]; then
        if grep -q "^$KEY[[:space:]]*=" "$FILE_PATH"; then
            sed -i '' "s|^$KEY[[:space:]]*=.*|$KEY = $VALUE|g" "$FILE_PATH"
        else
            echo "$KEY = $VALUE" >> "$FILE_PATH"
        fi
    fi
}

for CFG in ios/Flutter/Debug.xcconfig ios/Flutter/Profile.xcconfig ios/Flutter/Release.xcconfig; do
    set_xcconfig_kv "$CFG" "CODE_SIGNING_ALLOWED" "NO"
    set_xcconfig_kv "$CFG" "CODE_SIGNING_REQUIRED" "NO"
    set_xcconfig_kv "$CFG" "CODE_SIGN_IDENTITY" "\"\""
done
echo "[CI] ✅ CODE_SIGNING_* keys enforced in Flutter xcconfig files."

echo "[CI] --- Step 4: Installing Dependencies ---"
flutter pub get

cd ios
if [ ! -f "Podfile" ]; then
    echo "[CI] ❌ Podfile not found at ios/Podfile"
    exit 1
fi

if ! pod install; then
    echo "[CI] ⚠️ pod install failed, retrying with --repo-update..."
    pod install --repo-update
fi

# [CP] Check Pods Manifest.lock phase can fail if lock files drift.
if [ -f "Podfile.lock" ] && [ -f "Pods/Manifest.lock" ]; then
    cp "Podfile.lock" "Pods/Manifest.lock"
    echo "[CI] ✅ Synced Pods/Manifest.lock with Podfile.lock"
fi

# Ensure FLUTTER_ROOT is discoverable by Xcode build phases.
if [ ! -f "Flutter/Generated.xcconfig" ]; then
    echo "[CI] ❌ Flutter/Generated.xcconfig missing after flutter pub get"
    exit 1
fi
if ! grep -q "^FLUTTER_ROOT=" "Flutter/Generated.xcconfig"; then
    echo "[CI] ❌ FLUTTER_ROOT is missing in Flutter/Generated.xcconfig"
    exit 1
fi
echo "[CI] ✅ Flutter/Generated.xcconfig contains FLUTTER_ROOT"

echo "[CI] --- Step 5: Preparing xcodebuild output paths ---"
# Amaç: /Volumes/workspace veya / gibi read-only path'lere düşmeyi önlemek.
mkdir -p "$WORKSPACE_ROOT/tmp" "$WORKSPACE_ROOT/DerivedData"
rm -rf "$WORKSPACE_ROOT/resultbundle.xcresult" || true

if [ ! -w "$WORKSPACE_ROOT/tmp" ]; then
    echo "[CI] ❌ $WORKSPACE_ROOT/tmp is not writable."
    exit 1
fi

echo "[CI] ✅ Build output root: $WORKSPACE_ROOT"
echo "[CI] ✅ Writable tmp prepared: $WORKSPACE_ROOT/tmp"

echo "[CI] --- Post-Clone Script Completed Successfully! ---"