#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
# Build the Mac app, which carries the Safari extension (ADR-0022). Unsigned by default, which only proves that it
# compiles: macOS won't run an app with iCloud entitlements unless a development certificate signed it. SIGNED=1 uses
# automatic signing with the team from config/local.config.json, and registers this Mac with that team if it's new.
scripts/build/xcodegen.sh
signing=(CODE_SIGNING_ALLOWED=NO)
[ "${SIGNED:-0}" = "1" ] && signing=(-allowProvisioningUpdates -allowProvisioningDeviceRegistration)
xcodebuild build \
  -project apple/Satchel.xcodeproj -scheme SatchelMac -configuration Debug \
  -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath apple/build/DerivedData \
  "${signing[@]}" -quiet
echo "built Satchel.app -> apple/build/DerivedData/Build/Products/Debug/"
