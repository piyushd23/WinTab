import AppKit
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general, shortcuts, appearance, windows, exclusions, permissions, about

    var id: Self { self }

    var title: String {
        switch self {
        case .general: return "General"
        case .shortcuts: return "Keyboard Shortcuts"
        case .appearance: return "Appearance"
        case .windows: return "Window Behavior"
        case .exclusions: return "App Exclusions"
        case .permissions: return "Permissions"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .shortcuts: return "keyboard"
        case .appearance: return "paintbrush.fill"
        case .windows: return "macwindow.on.rectangle"
        case .exclusions: return "nosign"
        case .permissions: return "hand.raised.fill"
        case .about: return "info"
        }
    }

    var color: Color {
        switch self {
        case .general, .about: return .gray
        case .shortcuts: return .indigo
        case .appearance: return .blue
        case .windows: return .teal
        case .exclusions: return .red
        case .permissions: return .green
        }
    }
}

@MainActor
final class SettingsNavigation: ObservableObject {
    @Published var section: SettingsSection? = .general
}

/// Creates the settings window when needed and releases it on close, to keep idle memory low.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let services: AppServices
    private let navigation = SettingsNavigation()
    private var window: NSWindow?

    init(services: AppServices) {
        self.services = services
    }

    func show(_ section: SettingsSection? = nil) {
        if let section { navigation.section = section }
        let window = window ?? makeWindow()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.titlebarAppearsTransparent = true
        window.title = "\(AppInfo.name) Settings"
        window.contentViewController = NSHostingController(
            rootView: SettingsView(services: services, navigation: navigation)
        )
        window.setContentSize(NSSize(width: 760, height: 560))
        window.contentMinSize = NSSize(width: 640, height: 420)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    func windowDidResignKey(_ notification: Notification) {
        services.recorder.cancel()
    }

    func windowWillClose(_ notification: Notification) {
        services.recorder.cancel()
        window?.delegate = nil
        window = nil
    }
}
