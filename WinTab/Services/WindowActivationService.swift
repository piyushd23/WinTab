import AppKit
import ApplicationServices
import os

/// Brings a chosen window to the front using Accessibility and AppKit.
@MainActor
final class WindowActivationService: WindowActivating {
    private let discovery: WindowDiscoveryService
    private let preferences: () -> Preferences
    private let queue = DispatchQueue(label: "WinTab.activation", qos: .userInteractive)
    /// Identifies the latest request, so an older one stops waiting for confirmation.
    private let latest = OSAllocatedUnfairLock(initialState: 0)

    init(discovery: WindowDiscoveryService, preferences: @escaping () -> Preferences) {
        self.discovery = discovery
        self.preferences = preferences
    }

    func activate(_ id: WindowID, completion: @escaping @MainActor (ActivationResult) -> Void) {
        guard let window = discovery.catalog.window(id),
              let element = discovery.catalog.ref(for: id)?.axElement,
              let app = NSRunningApplication(processIdentifier: window.app.pid) else {
            return completion(.windowGone)
        }
        discovery.activationWillBegin(id)
        let raisesAll = preferences().activation == .allAppWindows
        let request = latest.withLock { $0 += 1; return $0 }
        let interval = Metrics.begin("activation")

        queue.async { [latest, weak self] in
            let result = Self.perform(element, app: app, raisesAll: raisesAll) {
                latest.withLock { $0 } != request
            }
            DispatchQueue.main.async {
                Metrics.end(interval)
                self?.discovery.activationDidEnd(id)
                completion(result)
            }
        }
    }

    func quitApp(of id: WindowID) -> Bool {
        guard let window = discovery.catalog.window(id), window.app.bundleID != "com.apple.finder",
              let app = NSRunningApplication(processIdentifier: window.app.pid) else { return false }
        // The polite way: the app may still ask about unsaved changes.
        return app.terminate()
    }

    func close(_ id: WindowID, completion: @escaping @MainActor (Bool) -> Void) {
        guard let window = discovery.catalog.window(id),
              let element = discovery.catalog.ref(for: id)?.axElement else { return completion(false) }
        queue.async { [weak self] in
            let button = element.element(kAXCloseButtonAttribute)
            let isPressed = button?.perform(kAXPressAction) == .success
            DispatchQueue.main.async {
                completion(isPressed)
                // Apps that keep closed windows in memory do not report them as destroyed.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.discovery.rescan(window.app.pid) }
            }
        }
    }

    nonisolated static func perform(
        _ window: AXElement, app: NSRunningApplication, raisesAll: Bool, isSuperseded: () -> Bool
    ) -> ActivationResult {
        if isSuperseded() { return .superseded }

        // Check the window itself first. If it is gone, nothing else may come forward instead.
        switch window.value(kAXRoleAttribute).error {
        case .success: break
        case .invalidUIElement: return .windowGone
        default: return app.isTerminated ? .windowGone : .appNotResponding
        }

        let application = AXElement.application(app.processIdentifier)
        if window.bool(kAXMinimizedAttribute) == true { window.set(kAXMinimizedAttribute, false) }
        if app.isHidden { app.unhide() }

        for attempt in 0..<2 {
            // Choose the window before activating, so the app comes forward with the right one.
            window.set(kAXMainAttribute, true)
            window.perform(kAXRaiseAction)
            app.activate(options: raisesAll ? [.activateAllWindows] : [])
            // Since macOS 14 a background app's activate() is only a request; this is not.
            application.set(kAXFrontmostAttribute, true)
            window.perform(kAXRaiseAction)

            // Restoring from the Dock or changing Space is animated, hence the longer second wait.
            for _ in 0..<(attempt == 0 ? 8 : 20) {
                if isSuperseded() { return .superseded }
                if application.bool(kAXFrontmostAttribute) == true, isInFront(window, of: application) {
                    return .activated
                }
                usleep(25_000)
            }
        }
        return .unconfirmed
    }

    nonisolated private static func isInFront(_ window: AXElement, of application: AXElement) -> Bool {
        application.element(kAXFocusedWindowAttribute) == window || application.element(kAXMainWindowAttribute) == window
    }
}
