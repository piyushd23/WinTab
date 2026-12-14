# Shared by the other scripts; not meant to be run directly.
cd "$(dirname "${BASH_SOURCE[0]}")/.."

DEVELOPER_DIR_PATH="$(xcode-select -p)"
SWIFT_FLAGS=()
if [[ "$DEVELOPER_DIR_PATH" == */CommandLineTools ]]; then
    # The macOS 27 SDK turns SwiftUI's @State into a macro whose plugin ships only with Xcode.
    # Without Xcode, build against the newest older SDK instead.
    if [[ -z "${SDKROOT:-}" ]]; then
        for sdk in "$DEVELOPER_DIR_PATH"/SDKs/MacOSX{26,15,14}.*.sdk; do
            if [[ -d "$sdk" ]]; then export SDKROOT="$sdk"; break; fi
        done
    fi
    SWIFT_FLAGS=(-Xswiftc -plugin-path -Xswiftc "$DEVELOPER_DIR_PATH/usr/lib/swift/host/plugins/testing")
fi
