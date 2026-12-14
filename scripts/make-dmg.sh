#!/bin/bash
# Builds the app and packs it into build/WinTab-<version>.dmg, ready to share.
set -euo pipefail
"$(dirname "$0")/build-app.sh"
cd "$(dirname "$0")/.."
VERSION="$(plutil -extract CFBundleShortVersionString raw WinTab/Resources/Info.plist)"
DMG="build/WinTab-$VERSION.dmg"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto build/WinTab.app "$STAGE/WinTab.app"
ln -s /Applications "$STAGE/Applications"
cp docs/INSTALL.txt "$STAGE/Read me first.txt"
rm -f "$DMG"
hdiutil create -quiet -volname "WinTab $VERSION" -srcfolder "$STAGE" -format UDZO "$DMG"
echo "Built $PWD/$DMG"
