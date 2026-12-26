#!/bin/bash
# Run once. Creates the update signing key in your login keychain, records its public half,
# and copies the private half so you can paste it into a GitHub secret.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/fetch-sparkle.sh
TOOL=build/deps/sparkle/bin/generate_keys
PUBLIC=scripts/update-public-key.txt
"$TOOL" --account markway >/dev/null
KEY="$("$TOOL" --account markway -p)"
if [ -f "$PUBLIC" ] && [ "$(cat "$PUBLIC")" != "$KEY" ]; then
  echo "錯誤：$PUBLIC 和鑰匙圈裡的金鑰不同。換掉它會讓已安裝的 Markway 無法更新，所以沒有修改。" >&2
  exit 1
fi
printf '%s\n' "$KEY" > "$PUBLIC"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
"$TOOL" --account markway -x "$TMP/key" >/dev/null
tr -d '\n' < "$TMP/key" | pbcopy
echo "金鑰已建立，私鑰已複製到剪貼簿（請勿貼到其他地方）。"
echo "在開啟的 GitHub 頁面新增 Secret："
echo "  Name:   SPARKLE_PRIVATE_KEY"
echo "  Secret: 直接貼上"
open "https://github.com/sz9751210/markway/settings/secrets/actions/new"
