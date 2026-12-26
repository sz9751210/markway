#!/bin/bash
# Downloads the pinned Sparkle release (the update framework and its signing tools) to build/deps/sparkle.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=2.11.1
SHA256=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
DIR=build/deps/sparkle
[ -f "$DIR/.version" ] && [ "$(cat "$DIR/.version")" = "$VERSION" ] && exit 0

mkdir -p build/deps
ARCHIVE="build/deps/Sparkle-$VERSION.tar.xz"
curl -fsSL "https://github.com/sparkle-project/Sparkle/releases/download/$VERSION/Sparkle-$VERSION.tar.xz" -o "$ARCHIVE"
echo "$SHA256  $ARCHIVE" | shasum -a 256 -c - >/dev/null || { echo "Sparkle checksum mismatch" >&2; rm -f "$ARCHIVE"; exit 1; }
rm -rf "$DIR"
mkdir -p "$DIR"
tar -xJf "$ARCHIVE" -C "$DIR"
rm -f "$ARCHIVE"
echo "$VERSION" > "$DIR/.version"
