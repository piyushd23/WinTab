import Foundation

/// The legal lifecycle of a switching session.
///
/// `preparing` may go straight to `committing` or `cancelling`: a quick tap releases the
/// modifier before the first window list has arrived.
struct SwitcherStateMachine {
    private(set) var state: SwitcherState = .idle

    static func canTransition(from: SwitcherState, to: SwitcherState) -> Bool {
        switch (from, to) {
        case (.idle, .preparing),
             (.preparing, .visible), (.preparing, .committing), (.preparing, .cancelling),
             (.visible, .navigating), (.visible, .committing), (.visible, .cancelling),
             (.navigating, .navigating), (.navigating, .committing), (.navigating, .cancelling),
             (.committing, .idle),
             (.cancelling, .idle):
            return true
        default:
            return false
        }
    }

    /// Moves to `next` if that is legal; otherwise leaves the state unchanged and returns false.
    @discardableResult
    mutating func transition(to next: SwitcherState) -> Bool {
        guard Self.canTransition(from: state, to: next) else { return false }
        state = next
        return true
    }
}
