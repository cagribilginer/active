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
# Değişkenlerin varlığını kontrol ediyoruz (Değerlerini basmıyoruz, sadece set edilmiş mi bakıyoruz)
echo "[CI] AR_GEOSPATIAL_API_KEY set? : ${AR_GEOSPATIAL_API_KEY:+yes}"
echo "[CI] BASE_URL set?             : ${BASE_URL:+yes}"
echo "[CI] GOOGLE_STT_API_KEY set?   : ${GOOGLE_CLOUD_STT_API_KEY:+yes}"
echo "[CI] GOOGLE_TTS_API_KEY set?   : ${GOOGLE_TTS_API_KEY:+yes}"
echo "[CI] STADIA_MAPS_API_KEY set?  : ${STADIA_MAPS_API_KEY:+yes}"
echo "[CI] SUPABASE_ANON_KEY set?    : ${SUPABASE_ANON_KEY:+yes}"
echo "[CI] SUPABASE_URL set?         : ${SUPABASE_URL:+yes}"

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

    # Native iOS (GARSession) tarafı .env asset bundlanmadığı için Swift
    # kaynağına direkt enjekte ediyoruz.
    sed -i '' "s|AR_GEOSPATIAL_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" ios/Runner/ARPlatformView.swift
    sed -i '' "s|AR_GEOSPATIAL_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" ios/Runner/AppDelegate.swift

    echo "[CI] ✅ Dart app_env + Swift AR placeholders updated."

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

echo "[CI] --- Step 4: Installing Dependencies ---"
flutter pub get

cd ios
pod install

echo "[CI] --- Step 5: Preparing xcodebuild output paths ---"
# Bazı CI komutları /Volumes/workspace altında result bundle/stream yazıyor.
# Bu dizin yazılabilir değilse build 65 ile düşer.
WORKSPACE_VOLUME_ROOT="/Volumes/workspace"
if [ -d "$WORKSPACE_VOLUME_ROOT" ]; then
    mkdir -p "$WORKSPACE_VOLUME_ROOT/tmp" "$WORKSPACE_VOLUME_ROOT/DerivedData" || true
    rm -rf "$WORKSPACE_VOLUME_ROOT/resultbundle.xcresult" || true

    # xcodebuild -resultStreamPath dosyanın var olmasını bekler.
    # Rastgele isimli stream path'i bilmiyoruz; en azından tmp dizininin yazılabilir
    # olduğundan emin olup CI komutunun touch/mkdir yapabilmesini sağlıyoruz.
    if [ ! -w "$WORKSPACE_VOLUME_ROOT/tmp" ]; then
        echo "[CI] ❌ $WORKSPACE_VOLUME_ROOT/tmp is not writable."
        echo "[CI]    Use a writable path for -resultBundlePath/-resultStreamPath (e.g. \$CI_WORKSPACE/tmp)."
        exit 1
    fi
    echo "[CI] ✅ $WORKSPACE_VOLUME_ROOT/tmp is writable."
else
    echo "[CI] ⚠️ $WORKSPACE_VOLUME_ROOT not found. Ensure xcodebuild paths point to a writable directory."
fi

echo "[CI] --- Post-Clone Script Completed Successfully! ---"