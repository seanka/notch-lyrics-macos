#!/bin/sh
# Builds Notch Lyrics. Every run gets its own build number, so rebuilds can be told apart.
# Open the result with "open" or from Finder. Started from a terminal, it would borrow that terminal's permissions.
set -eu
cd "$(dirname "$0")/.."

xcodegen generate --quiet
xcodebuild -project NotchLyrics.xcodeproj -scheme NotchLyrics -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData CURRENT_PROJECT_VERSION="$(date +%Y%m%d%H%M%S)" \
  -quiet build "$@"

echo "build/DerivedData/Build/Products/Release/NotchLyrics.app"
