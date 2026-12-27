#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
# Archive and export a signed build of the Mac app for App Store Connect (ADR-0016, ADR-0022). The export is an
# installer package, signed with a Mac installer certificate that Xcode finds or makes.
# Requires: the portal setup in docs/setup/apple.md and config/local.config.json with the Team ID.
scripts/build/xcodegen.sh
out=apple/build/release-mac
rm -rf "$out" && mkdir -p "$out"
xcodebuild archive \
  -project apple/Satchel.xcodeproj -scheme SatchelMac -configuration Release \
  -destination "generic/platform=macOS" -archivePath "$out/Satchel.xcarchive" \
  -allowProvisioningUpdates
# Without its web files the extension installs but does nothing, so fail now instead.
resources="$out/Satchel.xcarchive/Products/Applications/Satchel.app/Contents/PlugIns/SatchelSafari.appex/Contents/Resources"
for file in manifest.json library.html; do
  if [ ! -f "$resources/$file" ]; then
    echo "error: the archived Safari extension has no $file" >&2
    exit 1
  fi
done
team=$(node -p "require('./config/local.config.json').apple.developmentTeam")
sed "s/__TEAM_ID__/$team/" scripts/deploy/ExportOptions.plist > "$out/ExportOptions.plist"
xcodebuild -exportArchive -archivePath "$out/Satchel.xcarchive" \
  -exportOptionsPlist "$out/ExportOptions.plist" -exportPath "$out" -allowProvisioningUpdates
echo "exported: $(ls "$out"/*.pkg)"
