#!/bin/bash
# Builds build/Markway.app.
#   ARCHS="arm64 x86_64"   build for both kinds of Mac (default: this Mac only)
#   APP_NAME, BUNDLE_ID, VERSION, FEED_URL, PUBLIC_KEY can be overridden to make a separate copy for testing.
source "$(dirname "$0")/common.sh"
APP_NAME="${APP_NAME:-Markway}"
BUNDLE_ID="${BUNDLE_ID:-com.markway.app}"
VERSION="${VERSION:-$(tr -d '[:space:]' < VERSION)}"
FEED_URL="${FEED_URL:-https://github.com/sz9751210/markway/releases/latest/download/appcast.xml}"
# Verifies downloaded updates. Without it the app is built with updating turned off.
PUBLIC_KEY="${PUBLIC_KEY-$(cat scripts/update-public-key.txt 2>/dev/null || true)}"
ARCHS="${ARCHS:-$(uname -m)}"
OBJ="build/obj/$APP_NAME"
APP="build/$APP_NAME.app"
SPARKLE=build/deps/sparkle
./scripts/fetch-sparkle.sh

build_arch() {
  local out="$OBJ/$1"
  swift_flags "$1"
  mkdir -p "$out"
  swiftc "${FLAGS[@]}" -O -wmo -num-threads 8 -parse-as-library -module-name ArcmarkCore \
    -emit-library -static -emit-module -emit-module-path "$out/ArcmarkCore.swiftmodule" \
    -o "$out/libArcmarkCore.a" "${CORE_SOURCES[@]}"
  # Copied under another name because swiftc treats main.swift as a script, which conflicts with @main.
  cp Sources/ArcmarkApp/main.swift "$out/App.swift"
  swiftc "${FLAGS[@]}" -O -parse-as-library -module-name MarkwayApp -I "$out" -L "$out" -lArcmarkCore -lsqlite3 \
    -F "$SPARKLE" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    -o "$out/Markway" "$out/App.swift" Sources/ArcmarkApp/SparkleUpdater.swift
}
# Architectures build at the same time.
PIDS=()
for arch in $ARCHS; do build_arch "$arch" & PIDS+=($!); done
for pid in "${PIDS[@]}"; do wait "$pid"; done
BINARIES=()
for arch in $ARCHS; do BINARIES+=("$OBJ/$arch/Markway"); done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources/Arcmark_ArcmarkCore.bundle"
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/Markway"
ditto "$SPARKLE/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
cp -R Sources/ArcmarkCore/NoteEditor "$APP/Contents/Resources/Arcmark_ArcmarkCore.bundle/"
cp LICENSE "$APP/Contents/Resources/LICENSE"
cp "$SPARKLE/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE"

ICONSET="$OBJ/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>Markway</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>zh-Hant</string></array>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Used to read the title and address of your browser's current page when you press the save shortcut.</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
mkdir -p "$APP/Contents/Resources/en.lproj" "$APP/Contents/Resources/zh-Hant.lproj"
echo '"NSAppleEventsUsageDescription" = "Used to read the title and address of your browser'"'"'s current page when you press the save shortcut.";' > "$APP/Contents/Resources/en.lproj/InfoPlist.strings"
echo '"NSAppleEventsUsageDescription" = "按下收藏快捷鍵時，用來讀取瀏覽器目前網頁的名稱和網址。";' > "$APP/Contents/Resources/zh-Hant.lproj/InfoPlist.strings"
if [ -n "$PUBLIC_KEY" ]; then
  plutil -insert SUFeedURL -string "$FEED_URL" "$APP/Contents/Info.plist"
  plutil -insert SUPublicEDKey -string "$PUBLIC_KEY" "$APP/Contents/Info.plist"
  plutil -insert SUEnableAutomaticChecks -bool true "$APP/Contents/Info.plist"
fi
# The framework keeps its own signature; only the app around it needs signing.
codesign --force --sign - "$APP" 2>/dev/null
codesign --verify --deep --strict "$APP"
echo "Built $APP"
