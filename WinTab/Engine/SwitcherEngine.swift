import Combine
import CoreGraphics
import Foundation

/// Owns a switching session from shortcut press to activation. Knows nothing about the UI,
/// the event tap or Accessibility.
@MainActor
final class SwitcherEngine: ObservableObject {
    /// Non-nil exactly while the overlay should be on screen.
    @Published private(set) var session: SwitcherSession?

    /// Where each card is drawn; set by whoever lays out the overlay. Used for up/down.
    var cardFrames: [CGRect] = []
    /// Called whenever a session ends, so the keyboard layer can leave its session too.
    var onSessionEnded: ((UInt64) -> Void)?
    var onActivationFailed: ((ActivationResult) -> Void)?
    /// The selected app or window cannot be closed.
    var onCloseFailed: (() -> Void)?

    var state: SwitcherState { machine.state }

    private let windows: WindowProviding
    private let activator: WindowActivating
    private var machine = SwitcherStateMachine()
    private var token: UInt64 = 0
    /// Commands received before the first window list is available.
    private var pending: [KeyboardCommand.Action] = []
    private var opensBackward = false
    /// Where navigation resumes after the selected window disappears.
    private var anchorIndex = 0

    init(windows: WindowProviding, activator: WindowActivating) {
        self.windows = windows
        self.activator = activator
    }

    // MARK: Input

    func handle(_ command: KeyboardCommand) {
        if case .open(let backward) = command.action {
            open(token: command.token, backward: backward)
            return
        }
        guard state != .idle, command.token == token else { return }

        if state == .preparing {
            pending.append(command.action)
            if command.action == .cancel { cancel() }
            return
        }
        perform(command.action)
    }

    /// Selects the window something is being dragged over.
    func select(_ id: WindowID) {
        guard let current = session, current.selectedID != id, !current.closingIDs.contains(id),
              let index = current.windows.firstIndex(where: { $0.id == id }),
              machine.transition(to: .navigating) else { return }
        anchorIndex = index
        session?.selectedID = id
    }

    /// Commits a window chosen with the pointer.
    func choose(_ id: WindowID) {
        guard state == .visible || state == .navigating,
              session?.windows.contains(where: { $0.id == id }) == true else { return }
        session?.selectedID = id
        commit()
    }

    func cancel() {
        guard machine.transition(to: .cancelling) else { return }
        finish()
    }

    /// Re-reads the provider during a session, after windows opened, closed or changed.
    func windowsDidChange() {
        guard state == .visible || state == .navigating, let current = session else { return }

        let latest = windows.eligibleWindows
        let latestByID = Dictionary(uniqueKeysWithValues: latest.map { ($0.id, $0) })
        let known = Set(current.windows.map(\.id))

        // Keep cards where the user last saw them; newcomers go at the end.
        var updated = current
        updated.windows = current.windows.compactMap { latestByID[$0.id] }
            + latest.filter { !known.contains($0.id) }

        let selectionIsGone = updated.selectedIndex == nil
        if selectionIsGone {
            if state == .visible {
                updated.windows = latest
                updated.selectedID = initialSelection(in: latest)
            } else {
                // The user picked this window deliberately. Select nothing rather than
                // risk activating a neighbour they did not choose.
                anchorIndex = current.selectedIndex ?? anchorIndex
                updated.selectedID = nil
            }
        }
        if updated != current { session = updated }
    }

    // MARK: Session

    private func open(token newToken: UInt64, backward: Bool) {
        if state != .idle { cancel() }
        guard machine.transition(to: .preparing) else { return }
        token = newToken
        opensBackward = backward
        pending = []

        // Show cached windows at once and correct them when the refresh lands. Only the very
        // first use after launch can find the cache empty and has to wait.
        if windows.isReady { present() }
        windows.refresh { [weak self] in
            guard let self, self.token == newToken else { return }
            if self.state == .preparing {
                self.present()
            } else {
                self.windowsDidChange()
            }
        }
    }

    private func present() {
        let list = windows.eligibleWindows
        var new = SwitcherSession(token: token, windows: list, selectedID: initialSelection(in: list))

        let queued = pending
        pending = []
        // A tap that is already over: switch without flashing the overlay.
        if let end = queued.firstIndex(where: { $0 == .releaseModifiers || $0 == .confirm }) {
            for action in queued[..<end] { new.selectedID = selection(after: action, in: new) }
            commit(new)
            return
        }

        anchorIndex = new.selectedIndex ?? 0
        machine.transition(to: .visible)
        session = new
        queued.forEach(perform)
    }

    private func perform(_ action: KeyboardCommand.Action) {
        switch action {
        case .open:
            break
        case .next, .previous, .move:
            guard let current = session, let target = selection(after: action, in: current),
                  machine.transition(to: .navigating) else { return }
            session?.selectedID = target
            anchorIndex = session?.selectedIndex ?? 0
        case .quitApp:
            quitSelectedApp()
        case .closeWindow:
            closeSelectedWindow()
        case .confirm, .releaseModifiers:
            commit()
        case .cancel:
            cancel()
        }
    }

    private func quitSelectedApp() {
        guard let current = session, let index = current.selectedIndex else { return }
        let pid = current.windows[index].app.pid
        guard activator.quitApp(of: current.windows[index].id) else {
            onCloseFailed?()
            return
        }
        markClosing(Set(current.windows.filter { $0.app.pid == pid }.map(\.id)))
    }

    private func closeSelectedWindow() {
        guard let id = session?.selectedID else { return }
        let token = token
        markClosing([id])
        activator.close(id) { [weak self] isClosed in
            guard let self, !isClosed else { return }
            if self.token == token { self.session?.closingIDs.remove(id) }
            self.onCloseFailed?()
        }
    }

    /// Moves the selection off windows that are about to go, so that letting go of the modifier
    /// right away cannot bring one of them back to the front.
    private func markClosing(_ ids: Set<WindowID>) {
        guard var updated = session, let index = updated.selectedIndex,
              machine.transition(to: .navigating) else { return }
        updated.closingIDs.formUnion(ids)
        let order = updated.windows[index...] + updated.windows[..<index].reversed()
        updated.selectedID = order.first { !updated.closingIDs.contains($0.id) }?.id
        anchorIndex = updated.selectedIndex ?? 0
        session = updated
    }

    private func commit() {
        guard let session else { return }
        commit(session)
    }

    private func commit(_ session: SwitcherSession) {
        guard let target = session.selectedID else {
            cancel()
            return
        }
        guard machine.transition(to: .committing) else { return }
        activator.activate(target) { [weak self] result in
            switch result {
            case .activated, .superseded: break
            case .unconfirmed, .windowGone, .appNotResponding: self?.onActivationFailed?(result)
            }
        }
        // Activation finishes on its own; the next session may start meanwhile.
        finish()
    }

    private func finish() {
        machine.transition(to: .idle)
        pending = []
        if session != nil { session = nil }
        onSessionEnded?(token)
    }

    // MARK: Selection

    private func initialSelection(in list: [WindowInfo]) -> WindowID? {
        guard !list.isEmpty else { return nil }
        let current = windows.currentWindowID.flatMap { id in list.firstIndex { $0.id == id } }
        let index: Int
        if let current {
            index = wrapped(current + (opensBackward ? -1 : 1), list.count)
        } else {
            // Nothing in the list has focus, so the first entry is already "the other" window.
            index = opensBackward ? list.count - 1 : 0
        }
        return list[index].id
    }

    private func selection(after action: KeyboardCommand.Action, in session: SwitcherSession) -> WindowID? {
        let count = session.windows.count
        guard count > 0 else { return nil }
        guard let index = session.selectedIndex else {
            // The selection vanished: its old slot now holds the following window.
            let offset = action == .previous || action == .move(.left) ? -1 : 0
            return session.windows[wrapped(anchorIndex + offset, count)].id
        }

        let target: Int
        switch action {
        case .next, .move(.right):
            target = wrapped(index + 1, count)
        case .previous, .move(.left):
            target = wrapped(index - 1, count)
        case .move(let direction):
            target = neighbour(of: index, direction == .up ? .up : .down, count: count)
        default:
            target = index
        }
        return session.windows[target].id
    }

    /// The closest card in the row above or below, or the same card at the edge.
    private func neighbour(of index: Int, _ direction: MoveDirection, count: Int) -> Int {
        guard cardFrames.count == count else { return index }
        let current = cardFrames[index]
        let beyond = cardFrames.indices.filter {
            direction == .up ? cardFrames[$0].maxY <= current.minY : cardFrames[$0].minY >= current.maxY
        }
        let rowEdges = beyond.map { cardFrames[$0].minY }
        guard let row = direction == .up ? rowEdges.max() : rowEdges.min() else { return index }
        return beyond.filter { cardFrames[$0].minY == row }
            .min { abs(cardFrames[$0].midX - current.midX) < abs(cardFrames[$1].midX - current.midX) } ?? index
    }

    private func wrapped(_ index: Int, _ count: Int) -> Int {
        ((index % count) + count) % count
    }
}
