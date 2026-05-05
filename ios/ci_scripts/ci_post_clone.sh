#!/bin/sh

set -e

FLUTTER_ROOT=$HOME/flutter

if [ ! -d "$FLUTTER_ROOT" ]; then
    git clone https://github.com/flutter/flutter.git -b stable $FLUTTER_ROOT
fi

export PATH="$PATH:$FLUTTER_ROOT/bin"

flutter doctor

cd ..
flutter pub get
cd ios
pod install