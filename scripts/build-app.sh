#!/bin/sh
# Builds and signs Notch Lyrics, and prints where the result is. To use it, run install-app.sh instead.
#
# macOS must never find this copy, or Spotlight, "Open at Login" or a click could open it instead of the one in
# Applications. So it goes into a folder that Spotlight skips because of its name, and macOS is told to forget it.
set -eu
cd "$(dirname "$0")/.."

xcodegen generate --quiet
# Every build gets its own number, so that two can be told apart.
xcodebuild -project NotchLyrics.xcodeproj -scheme NotchLyrics -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build.noindex/DerivedData CURRENT_PROJECT_VERSION="$(date +%Y%m%d%H%M%S)" \
  -quiet build "$@" >&2

app="$PWD/build.noindex/DerivedData/Build/Products/Release/NotchLyrics.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$app" >&2 || true
echo "$app"
