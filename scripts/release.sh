#!/bin/bash
# Builds, signs, notarizes and zips a release. Requires Xcode and an Apple Developer account:
#   CODESIGN_IDENTITY  "Developer ID Application: Name (TEAMID)"
#   NOTARY_PROFILE     keychain profile made with `xcrun notarytool store-credentials`
set -euo pipefail
: "${CODESIGN_IDENTITY:?Set CODESIGN_IDENTITY to your Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool keychain profile}"
xcrun --find notarytool >/dev/null || { echo "notarytool needs Xcode" >&2; exit 1; }

"$(dirname "$0")/build-app.sh"
cd "$(dirname "$0")/../build"
VERSION="$(plutil -extract CFBundleShortVersionString raw WinTab.app/Contents/Info.plist)"
ZIP="WinTab-$VERSION.zip"
ditto -c -k --keepParent WinTab.app "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple WinTab.app
# Zip again so the download contains the stapled ticket.
rm "$ZIP"
ditto -c -k --keepParent WinTab.app "$ZIP"
spctl --assess --type execute --verbose WinTab.app
echo "Ready: $PWD/$ZIP"
