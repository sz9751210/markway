#!/bin/bash
# Packs build/$APP_NAME.app into build/$APP_NAME-VERSION.dmg, with a shortcut to Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
APP_NAME="${APP_NAME:-Markway}"
APP="build/$APP_NAME.app"
VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
DMG="build/$APP_NAME-$VERSION.dmg"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
# hdiutil sometimes reports "Resource busy" on build servers, so try a few times.
for attempt in 1 2 3; do
  hdiutil create -quiet -volname "$APP_NAME" -srcfolder "$STAGE" -format UDZO "$DMG" && break
  [ "$attempt" = 3 ] && exit 1
  sleep 3
done
echo "$DMG"
