import ApplicationServices
import Foundation

/// Receives Accessibility notifications for one application. Callbacks arrive on the main
/// run loop; registration talks to the other app and must happen on a worker thread.
final class AppObserver: @unchecked Sendable {
    typealias Handler = @MainActor (_ pid: pid_t, _ notification: String, _ element: AXElement) -> Void

    let pid: pid_t
    private let observer: AXObserver
    private let application: AXElement
    private let handler: Handler

    private static let notifications = [
        kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
    ]

    init?(pid: pid_t, handler: @escaping Handler) {
        var observer: AXObserver?
        let callback: AXObserverCallback = { _, element, notification, context in
            guard let context else { return }
            let this = Unmanaged<AppObserver>.fromOpaque(context).takeUnretainedValue()
            let name = notification as String
            let element = AXElement(raw: element)
            MainActor.assumeIsolated { this.handler(this.pid, name, element) }
        }
        guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return nil }
        self.pid = pid
        self.observer = observer
        self.handler = handler
        application = .application(pid)
    }

    /// The context passed to callbacks is unretained, so the owner must call `stop()` on the main
    /// thread before releasing the observer.
    @MainActor
    func start() {
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    @MainActor
    func stop() {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    /// Returns false if the app is not ready to be observed yet.
    func register() -> Bool {
        for name in Self.notifications {
            switch add(name, to: application) {
            case .success, .notificationAlreadyRegistered, .notificationUnsupported: continue
            default: return false
            }
        }
        return true
    }

    /// Destruction is only delivered for elements registered individually.
    func watchDestruction(of window: AXElement) {
        _ = add(kAXUIElementDestroyedNotification, to: window)
    }

    private func add(_ name: String, to element: AXElement) -> AXError {
        AXObserverAddNotification(observer, element.raw, name as CFString, Unmanaged.passUnretained(self).toOpaque())
    }
}
