#!/bin/bash
# Builds build/WinTab.app (universal, release).
#
# CODESIGN_IDENTITY   Signing identity. Defaults to the certificate from make-signing-cert.sh, or to
#                     ad-hoc without it. Ad-hoc builds lose their permissions with every build and
#                     cannot update themselves.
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

SELF_SIGNED="WinTab Self-Signed"
if [[ -z "${CODESIGN_IDENTITY:-}" ]] && security find-certificate -c "$SELF_SIGNED" >/dev/null 2>&1; then
    CODESIGN_IDENTITY="$SELF_SIGNED"
fi
IDENTITY="${CODESIGN_IDENTITY:--}"
# Apple's timestamps are only for certificates issued by Apple.
TIMESTAMP=--timestamp
[[ "$IDENTITY" == "-" || "$IDENTITY" == "$SELF_SIGNED" ]] && TIMESTAMP=--timestamp=none
codesign --force --options runtime "$TIMESTAMP" --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"
echo "Built $PWD/$APP"
