#!/bin/bash
# Runs the unit tests. With --integration, also drives real windows and keys: this takes over
# the screen for a few seconds and needs Accessibility permission for the app running it.
set -euo pipefail
source "$(dirname "$0")/common.sh"
if [[ "${1:-}" == "--integration" ]]; then
    export WINTAB_INTEGRATION=1
    shift
fi
swift test "${SWIFT_FLAGS[@]}" "$@"
