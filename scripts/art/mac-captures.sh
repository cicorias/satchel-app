#!/usr/bin/env bash
# Capture the library page for the Mac App Store screenshots: apple/build/screenshots/mac-*.png. The page is the built
# Safari extension's, with a made-up library (library-demo.mjs), drawn by WebKit so that it looks as it does in Safari.
set -euo pipefail
cd "$(dirname "$0")/../.."

scripts/build/extension.sh safari
out=apple/build/screenshots
mkdir -p "$out"

address=$(mktemp)
node scripts/art/library-demo.mjs >"$address" &
server=$!
trap 'kill "$server" 2>/dev/null || true; rm -f "$address"' EXIT
for _ in 1 2 3 4 5 6 7 8 9 10; do
  [ -s "$address" ] && break
  sleep 0.5
done
url=$(cat "$address")
[ -n "$url" ] || { echo "error: the demo library didn't start" >&2; exit 1; }

swift scripts/art/page-capture.swift \
  "$url#item=u_plain-text" light "$out/mac-library.png" \
  "$url#tag=engineering&item=u_sync-engines" light "$out/mac-tags.png" \
  "$url#q=notes&item=u_plain-text" dark "$out/mac-search.png"
