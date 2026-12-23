#!/bin/sh
# Builds and signs Notch Lyrics and puts it into Applications as "Notch Lyrics". Run it again for every new version.
#
# It never quits the app, never replaces anything it does not recognise, and leaves no second copy behind.
# Another folder can be named for trying it out: install-app.sh --into <folder>
set -eu
cd "$(dirname "$0")/.."

# Whoever builds this with their own certificate changes the team in project.yml, and nothing here.
team="$(sed -n 's/^ *DEVELOPMENT_TEAM: *\([A-Z0-9]\{10\}\) *$/\1/p' project.yml | head -n 1)"

folder=/Applications
if [ "${1:-}" = "--into" ]; then folder="$2"; fi
app="$folder/Notch Lyrics.app"

fail() {
  echo "$1" >&2
  exit 1
}

[ -n "$team" ] || fail "There is no team ID in project.yml. Nothing was changed."

# Only an app with our identifier and our signature is ours.
is_ours() {
  codesign --verify --strict -R "=identifier \"dev.notchlyrics.app\" and anchor apple generic and certificate leaf[subject.OU] = \"$team\"" "$1" 2>/dev/null
}

is_open() { pgrep -x NotchLyrics >/dev/null; }

check() {
  if is_open; then fail "Notch Lyrics is open. Quit it from its menu, then run this again. Nothing was changed."; fi
  if [ -e "$app" ] || [ -L "$app" ]; then
    is_ours "$app" || fail "There is something at \"$app\" that this project did not sign. Nothing was changed."
  fi
}

check
built="$(./scripts/build-app.sh)"
is_ours "$built" || fail "The new app is not signed as it should be. Nothing was changed."
# Building takes a while, and somebody may have opened it meanwhile.
check

# Copied next to its place first, so that the old version is only gone when the new one is complete.
next="$(mktemp -d "$folder/.notch-lyrics.XXXXXX")"
trap 'rm -rf "$next"' EXIT
ditto "$built" "$next/new.app"
is_ours "$next/new.app" || fail "The copy is damaged. Nothing was changed."
# From here on, that folder may hold the only copy of the old version, so it is not thrown away if something goes wrong.
trap - EXIT
if [ -e "$app" ]; then mv "$app" "$next/old.app" || { rm -rf "$next/new.app"; rmdir "$next"; fail "Could not replace \"$app\". Nothing was changed."; }; fi
if ! mv "$next/new.app" "$app"; then
  if [ ! -e "$next/old.app" ]; then rm -rf "$next"; fail "Could not put the app into \"$folder\"."; fi
  mv "$next/old.app" "$app" || fail "Could not put the new version into \"$folder\", nor the old one back. The old one is at \"$next/old.app\"."
  rm -rf "$next"
  fail "Could not put the app into \"$folder\". The version before is still there."
fi
rm -rf "$next"
# Once more, because macOS may have noticed the new build only after build-app.sh was done.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$built" >/dev/null 2>&1 || true
rm -rf "$built"

version() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Contents/Info.plist"; }
echo "Installed version $(version CFBundleShortVersionString), build $(version CFBundleVersion): $app"
