#!/bin/bash
# Check, build DictionApp (Release) and install it to /Applications.
#
# A failing check or build leaves the installed app alone. The app being replaced is kept in
# build/previous/, so you can go back. Set INSTALL_DIR to install somewhere else (it isn't launched).
set -euo pipefail
cd "$(dirname "$0")/.."

INSTALL_DIR="${INSTALL_DIR:-/Applications}"
APP="$INSTALL_DIR/DictionApp.app"
BUILT=build/DerivedData/Build/Products/Release/DictionApp.app

command -v xcodegen >/dev/null && xcodegen generate --quiet
scripts/check.sh

xcodebuild -project DictionApp.xcodeproj -scheme DictionMac -configuration Release \
  -derivedDataPath build/DerivedData -destination 'platform=macOS' -allowProvisioningUpdates build -quiet

# Copy next to the old app first, so a failed copy can't leave you without one.
NEW="$INSTALL_DIR/.DictionApp.new.app"
rm -rf "$NEW"
cp -R "$BUILT" "$NEW"

if [ "$INSTALL_DIR" = /Applications ] && pgrep -x DictionApp >/dev/null; then
  # Ask it to quit normally (not a kill), so a meeting in progress is saved first.
  osascript -l JavaScript -e 'ObjC.import("AppKit");
    $.NSRunningApplication.runningApplicationsWithBundleIdentifier("com.dictionapp.mac").js.forEach(app => app.terminate)' >/dev/null
  for _ in $(seq 1 60); do pgrep -x DictionApp >/dev/null || break; sleep 0.5; done
  if pgrep -x DictionApp >/dev/null; then
    rm -rf "$NEW"
    echo "DictionApp is still running. Quit it from the menu bar, then run this again." >&2
    exit 1
  fi
fi
if [ -d "$APP" ]; then
  rm -rf build/previous
  mkdir -p build/previous
  mv "$APP" build/previous/
  echo "Kept the previous version in build/previous/"
fi
mv "$NEW" "$APP"
echo "Installed $APP"
if [ "$INSTALL_DIR" = /Applications ]; then open "$APP"; fi
