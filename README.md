<div align="center">
  <img src="docs/logo.png" width="128" alt="WinTab logo">
  <h1>WinTab</h1>
  <p><strong>Windows-style Alt+Tab window switcher for macOS</strong></p>
  <p>Hold <kbd>Option</kbd> and press <kbd>Tab</kbd> to switch between individual windows, not just apps.</p>
  <p>
    <a href="https://github.com/piyushd23/WinTab/releases/latest">Download Latest Release</a> •
    <a href="#features">Features</a> •
    <a href="#installation">Installation</a> •
    <a href="#keyboard-shortcuts">Shortcuts</a> •
    <a href="#build-from-source">Build from Source</a>
  </p>
</div>

---

WinTab lives quietly in your menu bar, keeps your **window titles and keys on your Mac**, and has **no external dependencies**. Built natively for macOS 13 (Ventura) or later as a Universal Binary (Apple Silicon & Intel).

## Download

Get the latest pre-built release from [GitHub Releases](https://github.com/piyushd23/WinTab/releases/latest):

- **Disk Image (Recommended):** [`WinTab-<version>.dmg`](https://github.com/piyushd23/WinTab/releases/latest)
- **App Archive:** [`WinTab-<version>.app.zip`](https://github.com/piyushd23/WinTab/releases/latest)

> **Requirements:** macOS 13.0 or later (macOS 14+ for live window preview thumbnails).

## Features

- **Per-Window Switching:** Cycle through individual open windows in most-recently-used (MRU) order instead of switching by application.
- **Three Visual Layouts:** Choose between window previews, titles, or icons, in three sizes and Light or Dark appearance.
- **Live Window Previews:** Optional window thumbnails on macOS 14+ (captured in-memory only while the switcher is open).
- **Customizable Shortcuts:** Rebind trigger keys with built-in macOS shortcut conflict detection.
- **Menu Bar Control Center:** No Dock icon—manage settings, app exclusions, and Launch at Login right from the menu bar.
- **Update Now:** WinTab checks GitHub for a new version at most once a day and installs it when you click. Updates must carry the developer's signature.
- **Private & Lightweight:** Zero telemetry and zero dependencies. The only network use is the update check, which you can turn off, and native Swift/AppKit performance.

## Installation

1. Download **`WinTab-<version>.dmg`** (or **`WinTab-<version>.app.zip`**) from the [Releases page](https://github.com/piyushd23/WinTab/releases/latest).
2. Open the `.dmg` and drag **WinTab** into your **Applications** folder (or unzip and move `WinTab.app` to Applications).
3. **First launch (Gatekeeper):** Because WinTab is not notarized with an Apple Developer ID, macOS will block the first launch. Click **Done**, then open **System Settings > Privacy & Security**, scroll down, and click **Open Anyway** next to WinTab.
4. **Grant Accessibility Permission:** Turn on WinTab under **System Settings > Privacy & Security > Accessibility**. This is required to list windows, bring them forward, and listen for your switcher shortcut.
5. *(Optional)* **Grant Screen Recording Permission:** On macOS 14+, allow WinTab under **Privacy & Security > Screen Recording** to see live window previews. Without it, cards show the app icon. Previews are kept in memory only while the switcher is visible.

See [docs/INSTALL.txt](docs/INSTALL.txt) for quick-reference install notes.

## Keyboard Shortcuts

| Keys (default) | Action |
| --- | --- |
| <kbd>Option</kbd> + <kbd>Tab</kbd> | Open switcher, then select next window |
| <kbd>Option</kbd> + <kbd>Shift</kbd> + <kbd>Tab</kbd> | Select previous window |
| <kbd>Arrow keys</kbd> | Move through the window cards |
| Release <kbd>Option</kbd>, <kbd>Return</kbd>, or click | Switch to the selected window |
| <kbd>Q</kbd> | Quit the selected window's app (also <kbd>Command</kbd> + <kbd>Q</kbd>) |
| <kbd>W</kbd> | Close only the selected window |
| <kbd>Esc</kbd> | Cancel and close switcher |
| Drag onto a card | While dragging something, open the switcher and rest on a card for half a second: that window comes forward, ready for the drop |

Everything except the arrow keys can be customized in **Settings > Keyboard Shortcuts**.

## Build from Source

The build scripts work with Apple Command Line Tools alone, or you can open `WinTab.xcodeproj` in Xcode 16 or later.

```sh
# Build universal WinTab.app in build/WinTab.app
scripts/build-app.sh

# Launch the built app
open build/WinTab.app

# Build the release files: build/WinTab-<version>.dmg and .app.zip
scripts/make-dmg.sh

# Run unit tests (uses Swift Testing)
scripts/test.sh

# Run unit + integration tests (drives real windows/keys; requires Accessibility permission)
scripts/test.sh --integration
```

### Rebuilding & Permissions

macOS ties Accessibility and Screen Recording permissions to the app's code signature. `scripts/make-signing-cert.sh` creates a self-signed certificate once; builds signed with it keep their permissions. Without it, or `CODESIGN_IDENTITY`, builds are ad-hoc signed: after each one, remove WinTab from the permission list in System Settings and add it again.

### Versioning & Release

- `scripts/set-version.sh 1.1.0` updates the version number across the project; see [CHANGELOG.md](CHANGELOG.md).
- To publish an update: set the version, describe it in the changelog, commit, tag and push, run `scripts/make-dmg.sh`, then create a GitHub release from the tag with **both** files attached, names unchanged. Installed copies offer it within a day.
- Keep a backup of the signing certificate. Installed copies refuse updates signed with any other, including a later Developer ID.
- `scripts/release.sh` signs with a Developer ID, notarizes, staples, and zips the app (requires Xcode, an Apple Developer account, and the environment variables documented in the script).

## Known Limits

These come from using only public macOS APIs:

- **Spaces and full screen:** macOS lists an app's windows only for visible Spaces. WinTab remembers windows it has seen, so visit each Space once after launching. Whether choosing such a window changes Space also depends on *System Settings > Desktop & Dock > "When switching to an application, switch to a Space with open windows"*.
- **Stage Manager:** Windows in other stages are listed if the app reports them. Choosing one brings its stage forward at macOS's discretion.
- **Tabs:** Native tabs (Finder, Terminal) count as one window: the one currently showing.
- **Incomplete Accessibility support:** Some games and cross-platform apps do not describe their windows and may be missing, or cannot be raised individually.
- **Password fields:** While an app has secure input enabled, macOS hides key presses from every event tap, so the shortcut does not work.
- **Previews:** Minimized windows cannot be captured; they show their last picture or the app icon. Two windows of one app with the identical title and position fall back to the app icon because they cannot be told apart.
- **Shortcut conflicts:** macOS system shortcuts are detected. Shortcuts registered privately by other apps cannot be detected.
- WinTab's own settings window is not listed in the switcher.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for details on the internal design.
