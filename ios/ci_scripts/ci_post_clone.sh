#!/bin/sh

set -e

FLUTTER_ROOT=$HOME/flutter
if [ ! -d "$FLUTTER_ROOT" ]; then
    git clone https://github.com/flutter/flutter.git -b stable $FLUTTER_ROOT
fi
export PATH="$PATH:$FLUTTER_ROOT/bin"

cd "$CI_PRIMARY_REPOSITORY_PATH"
flutter pub get

cd "$CI_PRIMARY_REPOSITORY_PATH/ios"
pod install