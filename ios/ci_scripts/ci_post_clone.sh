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

# 4. iOS klasörüne git ve Pod'ları kur
cd ios
pod install