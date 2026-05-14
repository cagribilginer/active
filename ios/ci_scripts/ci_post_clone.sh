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
check_required_env "GCP_SERVICE_ACCOUNT_JSON" "$GCP_SERVICE_ACCOUNT_JSON"
check_required_env "GOOGLE_CLOUD_PROJECT_ID" "$GOOGLE_CLOUD_PROJECT_ID"
check_required_env "LATEST_GEMINI_TTS_API_KEY" "$LATEST_GEMINI_TTS_API_KEY"
check_required_env "STADIA_MAPS_API_KEY" "$STADIA_MAPS_API_KEY"
check_required_env "SUPABASE_ANON_KEY" "$SUPABASE_ANON_KEY"
check_required_env "SUPABASE_URL" "$SUPABASE_URL"

if [ -s "$MISSING_ENV_TMP" ]; then
    echo "[CI] ❌ Required environment variables are missing. Failing early."
    rm -f "$MISSING_ENV_TMP"
    exit 1
fi
rm -f "$MISSING_ENV_TMP"

# Xcode Cloud / browser copy-paste sometimes injects a trailing CR on secrets.
# A literal \r inside X-Goog-Api-Key breaks Places (New) + Routes from device builds.
AR_GEOSPATIAL_API_KEY=$(printf '%s' "$AR_GEOSPATIAL_API_KEY" | tr -d '\r')
export AR_GEOSPATIAL_API_KEY
echo "[CI] ✅ Normalized AR_GEOSPATIAL_API_KEY (stripped carriage returns)"

echo "[CI] --- Step 2.5: Materializing GCP service account JSON ---"
# pubspec.yaml declares assets/keys/ — the directory MUST exist or Flutter's
# asset bundler will fail during the Run Script build phase (PhaseScriptExecution).
mkdir -p assets/keys
if [ -n "$GCP_SERVICE_ACCOUNT_JSON" ]; then
    CRED_PATH="assets/keys/gcp_credentials.json"
    # Use printf, not echo: some shells interpret \n escapes and corrupt the
    # JSON private_key field. Xcode Cloud secrets should contain the raw JSON
    # with literal \n escape sequences inside private_key.
    printf '%s' "$GCP_SERVICE_ACCOUNT_JSON" | tr -d '\r' > "$CRED_PATH"
    chmod 600 "$CRED_PATH"
    if command -v python3 >/dev/null 2>&1; then
        python3 - "$CRED_PATH" <<'PY'
import json
import sys

path = sys.argv[1]
raw = open(path, "r", encoding="utf-8").read().strip()
if not raw or raw == "{}":
    print("[CI] ❌ GCP service account JSON is empty or placeholder.")
    sys.exit(1)

try:
    data = json.loads(raw)
except json.JSONDecodeError as exc:
    print(f"[CI] ❌ GCP service account JSON is invalid at line {exc.lineno}, column {exc.colno}.")
    print("[CI]    Paste the full raw JSON; keep private_key newline escapes as \\n.")
    sys.exit(1)

if not isinstance(data, dict):
    print("[CI] ❌ GCP service account JSON must be a JSON object.")
    print("[CI]    Do not wrap the entire JSON in extra quotes.")
    sys.exit(1)

required = ["type", "project_id", "private_key", "client_email", "token_uri"]
missing = [key for key in required if not data.get(key)]
if missing:
    print(f"[CI] ❌ GCP service account JSON missing required fields: {', '.join(missing)}")
    sys.exit(1)

if data.get("type") != "service_account":
    print("[CI] ❌ GCP credentials JSON is not a service_account key.")
    sys.exit(1)

private_key = data.get("private_key", "")
if "BEGIN PRIVATE KEY" not in private_key or "\n" not in private_key:
    print("[CI] ❌ GCP private_key is malformed.")
    print("[CI]    Use the downloaded service-account JSON directly; do not double-escape it.")
    sys.exit(1)

print("[CI] ✅ gcp_credentials.json is valid service-account JSON.")
PY
    else
        echo "[CI] ⚠️ python3 unavailable; skipping service-account JSON validation."
    fi
    echo "[CI] ✅ gcp_credentials.json created at assets/keys/."
else
    echo "{}" > assets/keys/gcp_credentials.json
    echo "[CI] ⚠️ GCP_SERVICE_ACCOUNT_JSON not set — placeholder gcp_credentials.json created to satisfy Flutter asset bundler."
fi

echo "[CI] --- Step 2.6: Creating .env for Flutter asset bundler ---"
# .env is declared as an asset in pubspec.yaml but is gitignored.
# The Flutter asset bundler (xcode_backend.sh build) will fail during
# xcodebuild archive if this file does not exist on disk.
#
# AR_GEOSPATIAL_API_KEY (Xcode Cloud env name) is the single shared Google key
# for this app: Places API (New) + Routes API + Maps SDK + ARCore Geospatial.
# Dart reads it via resolveArGeospatialApiKey / resolvePlacesApiKey /
# resolveRoutesApiKey; iOS native reads the same line through IOSDotEnv and
# the injected Swift literals (Step 3). Use one GCP credential with all of
# those APIs enabled; do not use legacy separate Maps/Places/Routes keys here.
cat > "$REPO_ROOT/.env" << EOF
BASE_URL=${BASE_URL:-}
GOOGLE_TTS_API_KEY=${GOOGLE_TTS_API_KEY:-}
LATEST_GEMINI_TTS_API_KEY=${LATEST_GEMINI_TTS_API_KEY:-}
GOOGLE_CLOUD_STT_API_KEY=${GOOGLE_CLOUD_STT_API_KEY:-}
GOOGLE_CLOUD_PROJECT_ID=${GOOGLE_CLOUD_PROJECT_ID:-}
AR_GEOSPATIAL_API_KEY=${AR_GEOSPATIAL_API_KEY:-}
STADIA_MAPS_API_KEY=${STADIA_MAPS_API_KEY:-}
SUPABASE_URL=${SUPABASE_URL:-}
SUPABASE_ANON_KEY=${SUPABASE_ANON_KEY:-}
GEMINI_API_KEY=${GEMINI_API_KEY:-}
EOF
echo "[CI] ✅ .env created from CI environment variables"
echo "[CI] --- Step 3: Injecting API Keys & URLs ---"
APP_ENV_PATH="lib/core/config/app_env.dart"

if [ -f "$APP_ENV_PATH" ]; then
    sed -i '' "s|SUPABASE_URL_PLACEHOLDER|$SUPABASE_URL|g" "$APP_ENV_PATH" && echo "[CI] ✅ URL Injected (SUPABASE_URL_PLACEHOLDER)"
    sed -i '' "s|SUPABASE_ANON_KEY_PLACEHOLDER|$SUPABASE_ANON_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ Anon Key Injected (SUPABASE_ANON_KEY_PLACEHOLDER)"
    sed -i '' "s|BASE_URL_PLACEHOLDER|$BASE_URL|g" "$APP_ENV_PATH" && echo "[CI] ✅ BASE_URL Injected (BASE_URL_PLACEHOLDER)"
    sed -i '' "s|STT_KEY_PLACEHOLDER|$GOOGLE_CLOUD_STT_API_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ STT Key Injected (STT_KEY_PLACEHOLDER)"
    sed -i '' "s|LATEST_GEMINI_TTS_API_KEY_PLACEHOLDER|$LATEST_GEMINI_TTS_API_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ Gemini TTS key injected (LATEST_GEMINI_TTS_API_KEY → app_env)"
    sed -i '' "s|STADIA_KEY_PLACEHOLDER|$STADIA_MAPS_API_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ Stadia Key Injected (STADIA_KEY_PLACEHOLDER)"
    # Same Xcode Cloud secret as Step 2.6 AR_GEOSPATIAL_API_KEY — compile-time
    # injection for Dart (Places New, Routes, maps resolvers) + sentinel check.
    sed -i '' "s|AR_GEOSPATIAL_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" "$APP_ENV_PATH" && echo "[CI] ✅ AR Geospatial Key Injected (app_env AR_GEOSPATIAL_PLACEHOLDER → AR_GEOSPATIAL_API_KEY)"
    sed -i '' "s|PROJECT_ID_PLACEHOLDER|$GOOGLE_CLOUD_PROJECT_ID|g" "$APP_ENV_PATH" && echo "[CI] ✅ GCP Project ID Injected (PROJECT_ID_PLACEHOLDER)"

    echo "[CI] ✅ Dart app_env placeholders updated."

    # Quick verification: surface any placeholders still present after injection.
    if grep -nE "SUPABASE_URL_PLACEHOLDER|SUPABASE_ANON_KEY_PLACEHOLDER|BASE_URL_PLACEHOLDER|STT_KEY_PLACEHOLDER|TTS_KEY_PLACEHOLDER|LATEST_GEMINI_TTS_API_KEY_PLACEHOLDER|STADIA_KEY_PLACEHOLDER|AR_GEOSPATIAL_PLACEHOLDER|PROJECT_ID_PLACEHOLDER" "$APP_ENV_PATH"; then
        echo "[CI] ⚠️ Above placeholders are STILL present (likely missing env vars in Xcode Cloud)."
    else
        echo "[CI] ✅ No placeholders remain in $APP_ENV_PATH."
    fi

    sed -i '' "s|AR_GEOSPATIAL_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" ios/Runner/ARPlatformView.swift && echo "[CI] ✅ ARPlatformView.swift updated"
    sed -i '' "s|AR_GEOSPATIAL_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" ios/Runner/AppDelegate.swift
    echo "✅ AR Key Injection attempted"

    echo "[CI] ✅ Dart app_env + Swift AR placeholders updated."
else
    echo "[CI] ❌ app_env.dart NOT FOUND at $APP_ENV_PATH"
    exit 1
fi

echo "[CI] --- Step 4: Installing Dependencies ---"
flutter pub get

cd ios
if [ ! -f "Podfile" ]; then
    echo "[CI] ❌ Podfile not found at ios/Podfile"
    exit 1
fi

if ! pod install; then
    echo "[CI] ⚠️ pod install failed, retrying with --repo-update..."
    if ! pod install --repo-update; then
        echo "[CI] ❌ pod install failed after --repo-update retry. Aborting."
        exit 1
    fi
fi

# [CP] Check Pods Manifest.lock build phase diffs these two files.
# Always sync them so the phase never fails due to lock file drift.
if [ -f "Podfile.lock" ]; then
    mkdir -p Pods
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
FLUTTER_ROOT_VAL="$(grep '^FLUTTER_ROOT=' "Flutter/Generated.xcconfig" | cut -d= -f2-)"
echo "[CI] ✅ FLUTTER_ROOT = $FLUTTER_ROOT_VAL"
if [ ! -d "$FLUTTER_ROOT_VAL" ]; then
    echo "[CI] ❌ FLUTTER_ROOT path does not exist on disk: $FLUTTER_ROOT_VAL"
    exit 1
fi
if [ ! -f "$FLUTTER_ROOT_VAL/packages/flutter_tools/bin/xcode_backend.sh" ]; then
    echo "[CI] ❌ xcode_backend.sh not found at $FLUTTER_ROOT_VAL/packages/flutter_tools/bin/"
    exit 1
fi
echo "[CI] ✅ xcode_backend.sh is present"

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
