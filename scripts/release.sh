#!/bin/bash
# Publishes a new version: tests, records the version, then pushes a tag.
# GitHub Actions builds, signs and publishes the installer from that tag.
# Usage: ./scripts/release.sh 0.2.0
set -euo pipefail
cd "$(dirname "$0")/.."
NEW="${1:-}"
fail() { echo "錯誤：$1" >&2; exit 1; }
[[ "$NEW" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "請輸入版本號，例如 ./scripts/release.sh 0.2.0"
[ "$(git branch --show-current)" = main ] || fail "請先切換到 main 分支"
[ -s scripts/update-public-key.txt ] || fail "還沒有簽章金鑰，請先執行 ./scripts/setup-signing-key.sh"
OTHER="$(git status --porcelain | grep -v 'scripts/update-public-key.txt$' || true)"
[ -z "$OTHER" ] || fail "還有未提交的修改：
$OTHER"
git fetch -q origin main
git merge-base --is-ancestor origin/main HEAD || fail "GitHub 上有較新的內容，請先執行 git pull"
OLD="$(tr -d '[:space:]' < VERSION)"
[ "$OLD" != "$NEW" ] && [ "$(printf '%s\n%s\n' "$OLD" "$NEW" | sort -V | tail -1)" = "$NEW" ] || fail "新版本必須大於目前的 $OLD"
[ -z "$(git tag -l "v$NEW")" ] || fail "標籤 v$NEW 已經存在"

./scripts/test.sh
echo "$NEW" > VERSION
git add VERSION scripts/update-public-key.txt
git commit -q -m "Release v$NEW"
git tag "v$NEW"
git push --atomic origin main "v$NEW"
echo "已送出 v$NEW，幾分鐘後會出現在 https://github.com/sz9751210/markway/releases"
echo "建置進度：https://github.com/sz9751210/markway/actions"
