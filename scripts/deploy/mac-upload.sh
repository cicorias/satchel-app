#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
# Upload the exported Mac package to App Store Connect (TestFlight). App Store Connect needs the macOS platform on the
# app first. The API key stays outside the repo:
#   ASC_KEY_ID, ASC_ISSUER_ID, and ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8
: "${ASC_KEY_ID:?set ASC_KEY_ID (see docs/setup/apple.md)}"
: "${ASC_ISSUER_ID:?set ASC_ISSUER_ID (see docs/setup/apple.md)}"
pkg=$(ls apple/build/release-mac/*.pkg)
xcrun altool --upload-app --type macos --file "$pkg" --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
