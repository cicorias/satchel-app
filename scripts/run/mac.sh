#!/usr/bin/env bash
# Build the Mac app signed for development, then open it. Safari finds the extension once the app has run.
# The first run registers this Mac with the team and needs the signing setup in docs/setup/apple.md.
set -euo pipefail
cd "$(dirname "$0")/../.."
SIGNED=1 scripts/build/mac.sh
bundle_id=$(node -p "require('./config/app.config.json').apple.bundleId")
osascript -e "quit app id \"$bundle_id\"" 2>/dev/null || true # not running is fine
open apple/build/DerivedData/Build/Products/Debug/Satchel.app
