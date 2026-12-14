import AppKit

/// Reacts to sleep, wake and fast user switching, after which neither the modifier state nor
/// the event tap can be taken for granted.
@MainActor
final class AppLifecycle: NSObject {
    private let services: AppServices

    init(services: AppServices) {
        self.services = services
        super.init()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(self, selector: #selector(suspend), name: name, object: nil)
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(resume), name: name, object: nil)
        }
    }

    @objc private func suspend() {
        services.keyboard.abortSession()
    }

    @objc private func resume() {
        services.keyboard.abortSession()
        services.recheck()
    }
}
