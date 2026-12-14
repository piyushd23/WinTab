import CoreGraphics
import Foundation

/// One window as read from Accessibility, before it is given an identity.
struct DiscoveredWindow: Equatable, @unchecked Sendable {
    let ref: WindowRef
    var title = ""
    var role = "AXWindow"
    var subrole: String? = "AXStandardWindow"
    var isMinimized = false
    var isFullscreen = false
    var frame: CGRect?
    var displayID: CGDirectDisplayID?
}

/// The result of reading one application's windows.
struct AppScan: @unchecked Sendable {
    let app: AppDescriptor
    /// The Space epoch when the scan started; see `WindowCatalog`.
    let epoch: Int
    /// False when the app did not answer. Cached windows are then left untouched.
    var isComplete = true
    /// Windows the app currently lists (Accessibility only lists the visible Spaces).
    var listed: [DiscoveredWindow] = []
    /// Known windows the app no longer lists but whose references still respond.
    var unlisted: [DiscoveredWindow] = []
    /// Subset of `unlisted` identified as background tabs of a listed window.
    var backgroundTabs: Set<WindowRef> = []
    /// Known windows whose references are no longer valid.
    var dead: Set<WindowRef> = []
    var focused: WindowRef?
}
