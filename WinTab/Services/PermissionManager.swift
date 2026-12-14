import AppKit
import ApplicationServices

/// Tracks Accessibility permission, which the app needs, and Screen Recording permission, which
/// only adds window previews.
@MainActor
final class PermissionManager: ObservableObject {
    @Published private(set) var isTrusted = AXIsProcessTrusted()
    @Published private(set) var canRecordScreen = CGPreflightScreenCaptureAccess()

    private var watchers = 0
    private var timer: Timer?

    init() {
        // Posted when any app's Accessibility permission changes. The name is undocumented, so it is
        // only a shortcut: every screen showing the status, and every use of the tap, also checks.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(permissionsChanged),
            name: Notification.Name("com.apple.accessibility.api"), object: nil
        )
    }

    func refresh() {
        let current = AXIsProcessTrusted()
        if current != isTrusted { isTrusted = current }
        let canRecord = CGPreflightScreenCaptureAccess()
        if canRecord != canRecordScreen { canRecordScreen = canRecord }
        updateTimer()
    }

    /// Shows the system prompt, which also adds the app to the list in System Settings.
    func request() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    func openSystemSettings() {
        let url = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        URL(string: url).map { _ = NSWorkspace.shared.open($0) }
    }

    /// Asks for window previews. macOS prompts once; after that, only System Settings can change it.
    func requestScreenRecording() {
        guard !CGRequestScreenCaptureAccess() else { return refresh() }
        let url = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        URL(string: url).map { _ = NSWorkspace.shared.open($0) }
    }

    /// Re-checks every second, but only while a screen is asking the user for permission.
    func beginWatching() {
        watchers += 1
        refresh()
    }

    func endWatching() {
        watchers = max(0, watchers - 1)
        updateTimer()
    }

    private func updateTimer() {
        let isNeeded = watchers > 0 && !isTrusted
        if isNeeded, timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        } else if !isNeeded {
            timer?.invalidate()
            timer = nil
        }
    }

    @objc private func permissionsChanged() {
        // The new value is not readable until shortly after the notification.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.refresh() }
    }
}
