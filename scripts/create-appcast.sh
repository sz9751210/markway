#!/bin/bash
# Signs a DMG and writes the update feed that installed copies read.
# Usage: SPARKLE_PRIVATE_KEY=... create-appcast.sh DMG DOWNLOAD_URL OUTPUT
set -euo pipefail
cd "$(dirname "$0")/.."
DMG="$1"; URL="$2"; OUT="$3"
VERSION="$(basename "$DMG" .dmg)"; VERSION="${VERSION##*-}"
: "${SPARKLE_PRIVATE_KEY:?The signing key is missing. Run scripts/setup-signing-key.sh and add it as a GitHub secret.}"
./scripts/fetch-sparkle.sh
# Prints: sparkle:edSignature="..." length="..."
SIGNATURE="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | build/deps/sparkle/bin/sign_update --ed-key-file - "$DMG")"
cat > "$OUT" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Markway</title>
    <item>
      <title>$VERSION</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$VERSION</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/sz9751210/markway/releases</sparkle:fullReleaseNotesLink>
      <enclosure url="$URL" type="application/octet-stream" $SIGNATURE />
    </item>
  </channel>
</rss>
XML
xmllint --noout "$OUT"
