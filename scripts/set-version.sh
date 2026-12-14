#!/bin/bash
# Sets the app version and raises the build number. Usage: scripts/set-version.sh 1.1.0
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:-}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Usage: $0 MAJOR.MINOR.PATCH" >&2; exit 1; }
PLIST=WinTab/Resources/Info.plist
BUILD=$(($(plutil -extract CFBundleVersion raw "$PLIST") + 1))
plutil -replace CFBundleShortVersionString -string "$VERSION" "$PLIST"
plutil -replace CFBundleVersion -string "$BUILD" "$PLIST"
echo "WinTab $VERSION ($BUILD). Next: update CHANGELOG.md, commit, then: git tag v$VERSION"
