#!/bin/bash
# Builds the two files of a release. Attach both to the GitHub release, names unchanged:
#   build/WinTab-<version>.dmg      for people to install
#   build/WinTab-<version>.app.zip  for installed copies to update themselves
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
ZIP="build/WinTab-$VERSION.app.zip"
rm -f "$ZIP"
ditto -c -k --keepParent build/WinTab.app "$ZIP"
echo "Built $PWD/$DMG"
echo "Built $PWD/$ZIP"
