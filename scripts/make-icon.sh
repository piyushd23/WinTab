#!/bin/bash
# Regenerates WinTab/Resources/AppIcon.icns from WinTab/UI/Components/Logo.swift.
set -euo pipefail
source "$(dirname "$0")/common.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
swiftc scripts/make-icon/main.swift WinTab/UI/Components/Logo.swift -o "$WORK/make-icon"
"$WORK/make-icon" "$WORK/AppIcon.iconset"
iconutil -c icns "$WORK/AppIcon.iconset" -o WinTab/Resources/AppIcon.icns
