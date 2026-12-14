import Foundation

enum SwitcherState: Equatable {
    case idle
    case preparing
    case visible
    case navigating
    case committing
    case cancelling
}

/// Everything the overlay needs to render one use of the switcher.
struct SwitcherSession: Equatable {
    let token: UInt64
    var windows: [WindowInfo]
    /// Nil when there is nothing to select, or when the selected window went away.
    var selectedID: WindowID?
    /// Windows the user asked to close. They stay listed until they are really gone.
    var closingIDs: Set<WindowID> = []

    var selectedIndex: Int? {
        selectedID.flatMap { id in windows.firstIndex { $0.id == id } }
    }
}
