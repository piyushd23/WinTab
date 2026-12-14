#!/bin/bash
# Builds build/WinTab.app (universal, release).
#
# CODESIGN_IDENTITY   Signing identity; ad-hoc when unset. macOS ties Accessibility permission to
#                     the signature, so ad-hoc builds must be granted access again after each build.
# ARCHS               Architectures, default "arm64 x86_64".
set -euo pipefail
source "$(dirname "$0")/common.sh"

ARCH_FLAGS=()
for arch in ${ARCHS:-arm64 x86_64}; do ARCH_FLAGS+=(--arch "$arch"); done
swift build -c release --product WinTab "${ARCH_FLAGS[@]}"
BIN="$(swift build -c release --product WinTab "${ARCH_FLAGS[@]}" --show-bin-path)"

APP="build/WinTab.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/WinTab" "$APP/Contents/MacOS/"
cp WinTab/Resources/Info.plist "$APP/Contents/"
cp WinTab/Resources/AppIcon.icns "$APP/Contents/Resources/"
strip -x "$APP/Contents/MacOS/WinTab"

IDENTITY="${CODESIGN_IDENTITY:--}"
TIMESTAMP=--timestamp
[[ "$IDENTITY" == "-" ]] && TIMESTAMP=--timestamp=none
codesign --force --options runtime "$TIMESTAMP" --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"
echo "Built $PWD/$APP"
