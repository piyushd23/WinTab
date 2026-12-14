# Architecture

```
event tap thread          main thread                                worker threads
----------------          -----------                                --------------
ShortcutInterpreter  -->  SwitcherEngine  -->  SwitcherPanelController
                            |        ^
                            |        +--  WindowDiscoveryService  <-->  WindowScanner (Accessibility)
                            v                  ^ WindowCatalog, WindowRecency, WindowFilterEngine
                          WindowActivationService  ----------------->   Accessibility, AppKit
```

`Core`, `Engine` and `Preferences` contain logic without system calls. `Services` wraps macOS. `AppServices` connects everything.

## Switching session

```
idle -> preparing -> visible -> navigating -> committing -> idle
            |           |           |
            +-----------+-----------+-------> cancelling -> idle
            +-- quick tap: straight to committing
```

- The interpreter decides synchronously whether to swallow a key and posts commands to the main thread. Every command carries a session token, so a late command cannot affect a newer session.
- The overlay opens from the cached window list. A refresh started at the same moment then corrects it.
- If the window the user picked disappears, nothing is selected. Releasing the modifier then cancels; another window is never activated in its place.
- The overlay appears after 50 ms, so quick taps switch without a flash.
- While the switcher is open, other keys are swallowed so they cannot reach the app behind it.

## Knowing the windows

Workspace and Accessibility notifications keep the catalog current. Nothing polls while the app is idle. Three short-lived timers exist: while the switcher is open, one compares modifier state (4 Hz) and one reads the pointer position (30 Hz), because macOS sends no mouse events to other apps during a drag; the third checks permission while a screen asking for it is visible (1 Hz).

**Identity.** Accessibility has no public persistent window ID. Elements compare equal for the same window, and that is the primary identity. If an app replaces an element, the new one inherits the identity only when title and frame match and there is exactly one candidate.

**Other Spaces.** A window that is no longer listed may be on another Space, closed but kept in memory, or a background tab. The catalog counts Space changes: a window that vanishes without one was closed or tabbed away and is dropped. Apps sometimes update before the Space change is announced, so a change within two seconds reverses that decision.

**Recency.** Focus events feed the app's own order. Window stacking is used once, at launch, as a first guess. While an activation is in flight, reports of the target app's previously focused window are ignored.

## Failure handling

| Event | Response |
| --- | --- |
| macOS disables the event tap | Check permission, then re-enable it |
| Permission revoked | Stop the tap and discovery; start again when granted |
| Modifier release never arrives | The session timer compares with the real state and commits |
| Sleep, wake, user switch | Cancel the session, re-check the tap |
| An app stops responding | Calls time out after 0.5 s; its known windows stay listed |

## Updates

`UpdateService` asks GitHub for the latest release at launch, on wake and when the popover opens, at most once a day. "Update Now" downloads `WinTab-<version>.app.zip`. `UpdateInstaller` requires an intact signature that meets the installed app's designated requirement (same identifier, same certificate) and the announced version before it swaps the app and reopens it. Control of the GitHub account alone is therefore not enough to push an update. Ad-hoc builds have no lasting identity and cannot update themselves.

## Measuring

Intervals `discovery`, `invocation`, `previews` and `activation` are signposts for Instruments, and debug log messages:

```sh
/usr/bin/log stream --debug --predicate 'subsystem == "app.wintab.WinTab"'
```

`invocation` runs from the first session update to the panel being ordered in, including the 50 ms delay.

### Measured

Release build 1.0.0, Apple silicon, macOS 27.2, one 2560 x 1664 display, everyday use with about eight apps open (14 December 2026). Small samples, not a benchmark.

| What | Result |
| --- | --- |
| Shortcut to overlay | 52-56 ms, of which 50 ms is the deliberate delay |
| Refresh of all windows | 28-53 ms (121 ms right after launch), while the overlay is already up |
| Full set of previews | 112-280 ms, filled in after the overlay appears |
| Activation, including confirmation | 10-184 ms |
| CPU | 0.01 s in the quietest 7 s interval; rises with app and window changes |
| Memory footprint | 30 MB after launch, about 54 MB in use |

Not measured: Instruments traces, Intel Macs, several displays, long-running memory.
