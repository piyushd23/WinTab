# WinTab

<img src="docs/logo.png" width="128" alt="WinTab logo">

Windows-style Alt+Tab for macOS. Hold Option and press Tab to switch between individual windows, not just apps. It lives in the menu bar, makes no network connections and has no dependencies. Requires macOS 13 or later.

| Keys (default) | Action |
| --- | --- |
| Option + Tab | Open, then next window |
| Option + Shift + Tab | Previous window |
| Arrow keys | Move through the cards |
| Release Option, Return, or click | Switch to the selected window |
| Esc | Cancel |

Everything except the arrow keys can be changed in Settings > Keyboard Shortcuts.

## Install

Open the `.dmg`, drag WinTab to Applications, and follow [the install notes](docs/INSTALL.txt). macOS blocks the first launch because the app is not notarized; System Settings > Privacy & Security > Open Anyway allows it.

## Build and run

```sh
scripts/build-app.sh            # build/WinTab.app, universal
open build/WinTab.app
scripts/test.sh                 # unit tests
scripts/test.sh --integration   # also drives real windows and keys
```

The scripts work with the Command Line Tools alone. `WinTab.xcodeproj` (Xcode 16 or later) builds the same files.

Tests use Swift Testing, because XCTest ships only with Xcode. The integration tests take over the screen for a few seconds and need Accessibility permission for the terminal or editor that runs them.

### Permissions

- **Accessibility** (required): list windows, bring one forward, notice the shortcut.
- **Screen Recording** (optional, macOS 14 or later): show a picture of each window. Without it, cards show the app icon. Pictures are taken only while the switcher is open and stay in memory.

macOS ties permissions to the code signature. Builds are ad-hoc signed unless `CODESIGN_IDENTITY` is set, so **after each rebuild** remove WinTab from the list in System Settings and add it again. Signing with a certificate avoids this.

### Versions and sharing

`scripts/set-version.sh 1.1.0` sets the version; changes are listed in [CHANGELOG.md](CHANGELOG.md). `scripts/make-dmg.sh` builds the disk image to share.

### Release

`scripts/release.sh` signs with a Developer ID, notarizes, staples and zips. It needs Xcode, an Apple Developer account, and the variables described at the top of the script.

## Known limits

These come from using only public macOS APIs.

- **Spaces and full screen.** macOS lists an app's windows only for visible Spaces. WinTab remembers windows it has seen, so visit each Space once after launching. Whether choosing such a window changes Space also depends on System Settings > Desktop & Dock > "When switching to an application, switch to a Space with open windows".
- **Stage Manager.** Windows in other stages are listed if the app reports them. Choosing one brings its stage forward at macOS's discretion.
- **Tabs.** Native tabs (Finder, Terminal) count as one window: the one showing.
- **Incomplete Accessibility support.** Some games and cross-platform apps do not describe their windows and may be missing, or cannot be raised individually.
- **Password fields.** While an app has secure input on, macOS hides key presses from every event tap, so the shortcut does not work.
- **Previews.** Minimized windows cannot be captured; they show their last picture, or the app icon. Two windows of one app with the same title and position get no picture, because they cannot be told apart.
- **Shortcut conflicts.** macOS shortcuts are detected. Those registered privately by other apps cannot be.
- WinTab's own settings window is not listed.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the design.
