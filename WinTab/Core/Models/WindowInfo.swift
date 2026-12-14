import CoreGraphics
import Foundation

/// Identity the app assigns to a window. Stable for as long as the window can be tracked;
/// never persisted, because macOS offers no public persistent window identifier.
struct WindowID: Hashable {
    let rawValue: UInt64
}

/// Opaque, hashable handle to the system object behind a window.
/// Production code wraps an `AXElement`; tests wrap plain values.
struct WindowRef: Hashable, @unchecked Sendable {
    let base: AnyHashable

    init(_ base: some Hashable) {
        self.base = AnyHashable(base)
    }
}

enum IneligibilityReason: Equatable {
    case systemProcess
    case notAWindow
    case utilityPanel
    case backgroundProcess
    case tooSmall
    case unreachable
    case minimized
    case appHidden
    case excludedByUser
}

enum Eligibility: Equatable {
    case eligible
    case ineligible(IneligibilityReason)
}

struct WindowInfo: Identifiable, Equatable {
    let id: WindowID
    var app: AppDescriptor
    var title: String
    var role: String
    var subrole: String?
    var isMinimized: Bool
    var isFullscreen: Bool
    /// Global coordinates with a top-left origin, as used by Accessibility and Core Graphics.
    var frame: CGRect?
    var displayID: CGDirectDisplayID?
    /// False once the window has left its app's window list without being destroyed or moved
    /// to another Space: ordered out, or a background tab.
    var isReachable = true
    var eligibility: Eligibility = .eligible
    var lastActivated: Date?

    var displayTitle: String {
        title.isEmpty ? app.name : title
    }
}

struct AppDescriptor: Equatable, Sendable {
    let pid: pid_t
    var bundleID: String?
    var name: String
    /// Whether the app has a normal Dock presence (`.regular` activation policy).
    var isRegular: Bool
    var isHidden: Bool
}
