#!/bin/sh
cd $CI_PRIMARY_REPOSITORY_PATH
git clone https://github.com/flutter/flutter.git -b stable $HOME/flutter
export PATH="$PATH:$HOME/flutter/bin"

flutter pub get
cd ios
pod install