#!/bin/bash
# Builds build/Markway.app.
#   APP_NAME / BUNDLE_ID can be overridden to make a separate copy for testing.
source "$(dirname "$0")/common.sh"
APP_NAME="${APP_NAME:-Markway}"
BUNDLE_ID="${BUNDLE_ID:-com.markway.app}"
OBJ="build/obj/$APP_NAME"
APP="build/$APP_NAME.app"
mkdir -p "$OBJ"

swiftc "${SWIFT_FLAGS[@]}" -O -wmo -num-threads 8 -parse-as-library -module-name ArcmarkCore \
  -emit-library -static -emit-module -emit-module-path "$OBJ/ArcmarkCore.swiftmodule" \
  -o "$OBJ/libArcmarkCore.a" "${CORE_SOURCES[@]}"
# Copied under another name because swiftc treats main.swift as a script, which conflicts with @main.
cp Sources/ArcmarkApp/main.swift "$OBJ/App.swift"
swiftc "${SWIFT_FLAGS[@]}" -O -parse-as-library -module-name MarkwayApp -I "$OBJ" -L "$OBJ" -lArcmarkCore -lsqlite3 \
  -o "$OBJ/Markway" "$OBJ/App.swift"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Arcmark_ArcmarkCore.bundle"
cp "$OBJ/Markway" "$APP/Contents/MacOS/Markway"
cp -R Sources/ArcmarkCore/NoteEditor "$APP/Contents/Resources/Arcmark_ArcmarkCore.bundle/"
cp LICENSE "$APP/Contents/Resources/LICENSE"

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
  <key>CFBundleShortVersionString</key><string>$(tr -d '[:space:]' < VERSION)</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>zh-Hant</string>
  <key>CFBundleLocalizations</key><array><string>zh-Hant</string></array>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP" 2>/dev/null
echo "Built $APP"
