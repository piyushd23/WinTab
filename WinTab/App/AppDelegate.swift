import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var services: AppServices?
    private var statusItem: StatusItemController?
    private var settings: SettingsWindowController?
    private var lifecycle: AppLifecycle?
    private var themeSubscription: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Xcode loads unit tests into the app; leave the keyboard alone then.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        if handOverToRunningCopy() { return }

        let preferences = PreferencesManager()
        let services = AppServices(preferences: preferences)
        let settings = SettingsWindowController(services: services)
        self.services = services
        self.settings = settings
        statusItem = StatusItemController(services: services, settings: settings)
        lifecycle = AppLifecycle(services: services)
        NSApp.mainMenu = MainMenu.make()

        themeSubscription = preferences.$values.map(\.theme).removeDuplicates().sink { theme in
            switch theme {
            case .system: NSApp.appearance = nil
            case .light: NSApp.appearance = NSAppearance(named: .aqua)
            case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
            }
        }
        services.start()

        if preferences.consumeFirstLaunch() || !services.permissions.isTrusted {
            settings.show(services.permissions.isTrusted ? .general : .permissions)
        } else if !preferences.values.startsInMenuBar {
            settings.show(.general)
        }
    }

    /// Opening the app again is the way back in when the menu-bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settings?.show()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        services?.recheck()
    }

    func applicationWillTerminate(_ notification: Notification) {
        services?.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Two copies would both react to the shortcut.
    private func handOverToRunningCopy() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let own = ProcessInfo.processInfo.processIdentifier
        guard let other = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first(where: { $0.processIdentifier != own && !$0.isTerminated }) else { return false }
        other.activate(options: [])
        NSApp.terminate(nil)
        return true
    }
}
