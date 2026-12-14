import AppKit
import ApplicationServices

enum WindowActivity {
    case appLaunched(NSRunningApplication)
    case appTerminated(pid_t)
    case appActivated(NSRunningApplication)
    case appVisibilityChanged(pid_t, isHidden: Bool)
    case spaceChanged
    case windowCreated(pid_t)
    case windowFocused(pid_t, WindowRef)
    case windowMinimized(pid_t, WindowRef, Bool)
    case windowDestroyed(pid_t, WindowRef)
}

/// Translates workspace and Accessibility notifications into `WindowActivity`.
/// This is what keeps the catalog current without polling.
@MainActor
final class WindowActivityTracker: NSObject {
    var onActivity: ((WindowActivity) -> Void)?

    private var observers: [pid_t: AppObserver] = [:]
    private let queue = DispatchQueue(label: "WinTab.observer-registration", qos: .utility)
    private static let retryDelays: [TimeInterval] = [0.5, 1, 2, 4]

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        for (name, selector) in [
            (NSWorkspace.didLaunchApplicationNotification, #selector(appLaunched)),
            (NSWorkspace.didTerminateApplicationNotification, #selector(appTerminated)),
            (NSWorkspace.didActivateApplicationNotification, #selector(appActivated)),
            (NSWorkspace.didHideApplicationNotification, #selector(appHidden)),
            (NSWorkspace.didUnhideApplicationNotification, #selector(appUnhidden)),
            (NSWorkspace.activeSpaceDidChangeNotification, #selector(spaceChanged)),
        ] {
            center.addObserver(self, selector: selector, name: name, object: nil)
        }
    }

    func stop() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        observers.values.forEach { $0.stop() }
        observers = [:]
    }

    /// Starts observing an app's windows. Does nothing if it already is observed.
    func observe(_ pid: pid_t) {
        guard observers[pid] == nil else { return }
        let observer = AppObserver(pid: pid) { [weak self] pid, notification, element in
            self?.received(notification, pid: pid, element: element)
        }
        guard let observer else { return }
        observers[pid] = observer
        observer.start()
        register(observer, attempt: 0)
    }

    func watchDestruction(of windows: [WindowRef], pid: pid_t) {
        guard let observer = observers[pid] else { return }
        let elements = windows.compactMap(\.axElement)
        queue.async { elements.forEach(observer.watchDestruction) }
    }

    /// Apps often refuse observers while launching, so registration retries a few times and then
    /// gives up; the next `observe` call after that starts over.
    private func register(_ observer: AppObserver, attempt: Int) {
        queue.async { [weak self] in
            let isRegistered = observer.register()
            DispatchQueue.main.async {
                guard let self, self.observers[observer.pid] === observer, !isRegistered else { return }
                guard attempt < Self.retryDelays.count else {
                    self.stopObserving(observer.pid)
                    return
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.retryDelays[attempt]) { [weak self] in
                    guard let self, self.observers[observer.pid] === observer else { return }
                    self.register(observer, attempt: attempt + 1)
                }
            }
        }
    }

    private func stopObserving(_ pid: pid_t) {
        guard let observer = observers.removeValue(forKey: pid) else { return }
        observer.stop()
    }

    private func received(_ notification: String, pid: pid_t, element: AXElement) {
        let ref = WindowRef(element)
        switch notification {
        case kAXWindowCreatedNotification: onActivity?(.windowCreated(pid))
        case kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification:
            onActivity?(.windowFocused(pid, ref))
        case kAXWindowMiniaturizedNotification: onActivity?(.windowMinimized(pid, ref, true))
        case kAXWindowDeminiaturizedNotification: onActivity?(.windowMinimized(pid, ref, false))
        case kAXUIElementDestroyedNotification: onActivity?(.windowDestroyed(pid, ref))
        default: break
        }
    }

    // MARK: Workspace notifications

    private func app(_ notification: Notification) -> NSRunningApplication? {
        notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    }

    @objc private func appLaunched(_ notification: Notification) {
        app(notification).map { onActivity?(.appLaunched($0)) }
    }

    @objc private func appTerminated(_ notification: Notification) {
        guard let app = app(notification) else { return }
        stopObserving(app.processIdentifier)
        onActivity?(.appTerminated(app.processIdentifier))
    }

    @objc private func appActivated(_ notification: Notification) {
        app(notification).map { onActivity?(.appActivated($0)) }
    }

    @objc private func appHidden(_ notification: Notification) {
        app(notification).map { onActivity?(.appVisibilityChanged($0.processIdentifier, isHidden: true)) }
    }

    @objc private func appUnhidden(_ notification: Notification) {
        app(notification).map { onActivity?(.appVisibilityChanged($0.processIdentifier, isHidden: false)) }
    }

    @objc private func spaceChanged() {
        onActivity?(.spaceChanged)
    }
}
