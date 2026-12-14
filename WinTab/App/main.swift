import AppKit

// A plain AppKit entry point: the app has no SwiftUI scenes, only a status item, a panel that
// appears on demand and a settings window created when first opened.
MainActor.assumeIsolated {
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate
    withExtendedLifetime(delegate) { application.run() }
}
