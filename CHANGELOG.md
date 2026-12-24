# Changelog

Versions follow [Semantic Versioning](https://semver.org). To start a new one, run `scripts/set-version.sh 1.1.0` and describe it here.

## 1.4.1 (2026-12-24)

- Remove the menu-bar icon tooltip so "WinTab: On" no longer pops up near the menu bar.

## 1.4.0 (2026-12-22)

- Only show applications that appear in the Dock; menu-bar-only and background apps are no longer listed in the switcher.

## 1.3.0 (2026-12-14)

- Drag and drop between windows: while dragging, open the switcher and rest on a card for half a second to bring that window forward, then drop.
- Cards light up under the pointer.

## 1.2.0 (2026-12-14)

- While the switcher is open, press Q to quit the selected window's app, or W to close only that window. Apps can still ask about unsaved changes.

## 1.1.0 (2026-12-14)

- Update from inside the app: WinTab tells you about a new version and installs it with "Update Now". The daily check can be turned off in Settings > General.
- Show previews for apps that keep an invisible window behind the visible one, such as Brave and Claude.
- Builds now have a lasting signature, so permissions survive updates. Coming from 1.0, remove WinTab from the permission lists once and add it again.

## 1.0.1 (2026-12-14)

- Correct the instructions for renewing Accessibility access after an update.

## 1.0.0 (2026-12-14)

First release.

- Switch between individual windows with Option + Tab, most recently used first.
- Three layouts: window previews, titles and icons, in three sizes and light or dark.
- Optional window previews (macOS 14 or later, needs Screen Recording permission).
- Menu-bar control center and a settings window.
- Custom shortcuts with conflict detection, app exclusions, launch at login.
