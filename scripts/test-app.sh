#!/bin/sh
# Tests the app's own code. Opens no window and never touches Spotify, the network or the user's files.
set -eu
cd "$(dirname "$0")/.."

xcodegen generate --quiet
xcodebuild -project NotchLyrics.xcodeproj -scheme NotchLyricsTests -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build.noindex/TestData -quiet test "$@"
