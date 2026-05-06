#!/bin/sh

set -e

FLUTTER_ROOT=$HOME/flutter
if [ ! -d "$FLUTTER_ROOT" ]; then
    git clone https://github.com/flutter/flutter.git -b stable $FLUTTER_ROOT
fi
export PATH="$PATH:$FLUTTER_ROOT/bin"

flutter precache --ios

cd "$CI_PRIMARY_REPOSITORY_PATH"
flutter pub get

# API Key ve URL Enjeksiyonları
sed -i '' "s|AR_GEOSPATIAL_PLACEHOLDER|$AR_GEOSPATIAL_API_KEY|g" ios/Runner/AppDelegate.swift

# Dart tarafında kullanılan değerler (AppDelegate yerine app_env.dart)
sed -i '' "s|BASE_URL_PLACEHOLDER|$BASE_URL|g" lib/core/config/app_env.dart
sed -i '' "s|STT_KEY_PLACEHOLDER|$GOOGLE_CLOUD_STT_API_KEY|g" lib/core/config/app_env.dart
sed -i '' "s|TTS_KEY_PLACEHOLDER|$GOOGLE_TTS_API_KEY|g" lib/core/config/app_env.dart
sed -i '' "s|STADIA_KEY_PLACEHOLDER|$STADIA_MAPS_API_KEY|g" lib/core/config/app_env.dart
sed -i '' "s|SUPABASE_ANON_PLACEHOLDER|$SUPABASE_ANON_KEY|g" lib/core/config/app_env.dart
sed -i '' "s|SUPABASE_URL_PLACEHOLDER|$SUPABASE_URL|g" lib/core/config/app_env.dart

# 4. iOS klasörüne git ve Pod'ları kur
cd ios
pod install