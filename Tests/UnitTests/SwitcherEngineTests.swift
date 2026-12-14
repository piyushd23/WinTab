import CoreGraphics
import Testing
@testable import WinTab

@MainActor
@Suite struct SwitcherEngineTests {
    let windows: FakeWindows
    let activator = FakeActivator()
    let engine: SwitcherEngine

    init() {
        windows = FakeWindows(5)
        engine = SwitcherEngine(windows: windows, activator: activator)
    }

    private var selected: UInt64? { engine.session?.selectedID?.rawValue }

    private func send(_ actions: KeyboardCommand.Action..., token: UInt64 = 1) {
        actions.forEach { engine.handle(KeyboardCommand(token: token, action: $0)) }
    }

    @Test func openSelectsPreviousWindowAndReleaseActivatesIt() {
        send(.open(backward: false))
        #expect(engine.state == .visible)
        #expect(selected == 2)
        send(.releaseModifiers)
        #expect(activator.activated == [2])
        #expect(engine.state == .idle)
        #expect(engine.session == nil)
    }

    @Test func forwardNavigationWraps() {
        send(.open(backward: false), .next, .next, .next)
        #expect(engine.state == .navigating)
        #expect(selected == 5)
        send(.next)
        #expect(selected == 1)
    }

    @Test func backwardNavigationWraps() {
        send(.open(backward: false), .previous, .previous)
        #expect(selected == 5)
    }

    @Test func openingBackwardSelectsLastWindow() {
        send(.open(backward: true))
        #expect(selected == 5)
    }

    @Test func withoutFocusedWindowTheFirstIsSelected() {
        windows.currentWindowID = nil
        send(.open(backward: false))
        #expect(selected == 1)
    }

    @Test func arrowKeysFollowTheGrid() {
        send(.open(backward: false))
        // Rows: 1 2 3 / 4 5
        engine.cardFrames = (0..<5).map { CGRect(x: $0 % 3 * 100, y: $0 / 3 * 100, width: 90, height: 90) }
        send(.move(.down))
        #expect(selected == 5)
        send(.move(.down))
        #expect(selected == 5)
        send(.move(.up))
        #expect(selected == 2)
        send(.move(.up))
        #expect(selected == 2)
        send(.move(.right), .move(.down))
        #expect(selected == 5, "a short last row catches the selection")
        send(.move(.left))
        #expect(selected == 4)
    }

    @Test func cancelActivatesNothing() {
        send(.open(backward: false), .next, .cancel)
        #expect(engine.state == .idle)
        #expect(engine.session == nil)
        send(.releaseModifiers)
        #expect(activator.activated.isEmpty)
    }

    @Test func noWindowsShowsEmptySessionAndReleaseDoesNothing() {
        windows.eligibleWindows = []
        windows.currentWindowID = nil
        send(.open(backward: false), .next)
        #expect(engine.session?.windows.isEmpty == true)
        send(.releaseModifiers)
        #expect(engine.state == .idle)
        #expect(activator.activated.isEmpty)
    }

    @Test func quickTapBeforeFirstDiscoveryStillSwitches() {
        windows.isReady = false
        send(.open(backward: false), .next, .releaseModifiers)
        #expect(engine.state == .preparing)
        #expect(activator.activated.isEmpty)
        windows.finishRefresh()
        #expect(activator.activated == [3])
        #expect(engine.state == .idle)
    }

    @Test func cancelWhilePreparing() {
        windows.isReady = false
        send(.open(backward: false), .cancel)
        #expect(engine.state == .idle)
        windows.finishRefresh()
        #expect(engine.session == nil)
        #expect(activator.activated.isEmpty)
    }

    @Test func staleCommandsAndRefreshesAreIgnored() {
        send(.open(backward: false), .cancel)
        send(.open(backward: false), token: 2)
        send(.releaseModifiers, token: 1)
        #expect(engine.state == .visible)
        #expect(activator.activated.isEmpty)
        windows.finishRefresh()
        #expect(engine.session?.token == 2)
    }

    @Test func reopeningReplacesAnUnfinishedSession() {
        var ended: [UInt64] = []
        engine.onSessionEnded = { ended.append($0) }
        send(.open(backward: false))
        send(.open(backward: false), token: 2)
        #expect(ended == [1])
        #expect(engine.session?.token == 2)
    }

    @Test func closedWindowLeavesSelectionAlone() {
        send(.open(backward: false), .next)
        windows.eligibleWindows.removeAll { $0.id.rawValue == 5 }
        engine.windowsDidChange()
        #expect(selected == 3)
        #expect(engine.session?.windows.count == 4)
    }

    @Test func losingTheChosenWindowNeverActivatesAnother() {
        send(.open(backward: false), .next)
        windows.eligibleWindows.removeAll { $0.id.rawValue == 3 }
        engine.windowsDidChange()
        #expect(engine.session != nil)
        #expect(selected == nil)
        send(.releaseModifiers)
        #expect(activator.activated.isEmpty)
        #expect(engine.state == .idle)
    }

    @Test func navigationResumesWhereTheLostWindowWas() {
        send(.open(backward: false), .next)
        windows.eligibleWindows.removeAll { $0.id.rawValue == 3 }
        engine.windowsDidChange()
        send(.next)
        #expect(selected == 4)
    }

    @Test func staleCacheIsCorrectedBeforeTheUserNavigates() {
        send(.open(backward: false))
        windows.eligibleWindows.removeAll { $0.id.rawValue == 2 }
        windows.finishRefresh()
        #expect(selected == 3)
        #expect(engine.state == .visible)
    }

    @Test func newWindowsJoinAtTheEndWithoutMovingTheSelection() {
        send(.open(backward: false), .next)
        windows.eligibleWindows.insert(makeWindow(9), at: 0)
        engine.windowsDidChange()
        #expect(engine.session?.windows.map(\.id.rawValue) == [1, 2, 3, 4, 5, 9])
        #expect(selected == 3)
    }

    @Test func clickingACardActivatesIt() {
        send(.open(backward: false))
        engine.choose(WindowID(rawValue: 4))
        #expect(activator.activated == [4])
        #expect(engine.state == .idle)
    }

    @Test func draggingOverACardSelectsItAndReleasingGoesThere() {
        send(.open(backward: false))
        engine.select(WindowID(rawValue: 4))
        #expect(selected == 4 && engine.state == .navigating)
        engine.select(WindowID(rawValue: 99))
        #expect(selected == 4)
        send(.releaseModifiers)
        #expect(activator.activated == [4])
    }

    @Test func failedActivationIsReported() {
        activator.result = .windowGone
        var failure: ActivationResult?
        engine.onActivationFailed = { failure = $0 }
        send(.open(backward: false), .releaseModifiers)
        #expect(failure == .windowGone)
        #expect(activator.activated == [2], "no fallback window")
    }

    @Test func quittingMovesOnToAnotherAppAndKeepsTheSwitcherOpen() {
        let other = makeApp(200, name: "Other")
        windows.eligibleWindows = [makeWindow(1), makeWindow(2, app: other), makeWindow(3, app: other), makeWindow(4)]
        send(.open(backward: false), .quitApp)
        #expect(activator.quit == [2])
        #expect(selected == 4, "not window 3: it belongs to the app that is quitting")
        windows.eligibleWindows.removeAll { $0.app.pid == 200 }
        engine.windowsDidChange()
        #expect(engine.session?.windows.count == 2)
        send(.releaseModifiers)
        #expect(activator.activated == [4])
    }

    @Test func quittingTheOnlyAppThenReleasingActivatesNothing() {
        send(.open(backward: false), .quitApp)
        #expect(selected == nil)
        send(.releaseModifiers)
        #expect(activator.activated.isEmpty && engine.state == .idle)
    }

    @Test func closingTheLastCardSelectsTheOneBefore() {
        send(.open(backward: true), .closeWindow)
        #expect(activator.closed == [5])
        #expect(selected == 4)
    }

    @Test func refusalIsReported() {
        activator.canClose = false
        var failures = 0
        engine.onCloseFailed = { failures += 1 }
        send(.open(backward: false), .quitApp)
        #expect(selected == 2, "nothing is quitting, so stay")
        send(.closeWindow)
        #expect(failures == 2)
        #expect(engine.session?.closingIDs.isEmpty == true)
    }

    @Test func rapidSessionsStayIndependent() {
        for token in UInt64(1)...200 {
            send(.open(backward: token % 2 == 0), .next, .releaseModifiers, token: token)
            #expect(engine.state == .idle)
        }
        #expect(activator.activated.count == 200)
    }
}

@Suite struct SwitcherStateMachineTests {
    static let all: [SwitcherState] = [.idle, .preparing, .visible, .navigating, .committing, .cancelling]

    @Test func documentedLifecyclesAreLegal() {
        for path: [SwitcherState] in [
            [.preparing, .visible, .navigating, .committing, .idle],
            [.preparing, .visible, .cancelling, .idle],
        ] {
            var machine = SwitcherStateMachine()
            for state in path {
                let moved = machine.transition(to: state)
                #expect(moved)
            }
        }
    }

    @Test func illegalTransitionsLeaveTheStateUnchanged() {
        var machine = SwitcherStateMachine()
        for state in Self.all where state != .preparing {
            let moved = machine.transition(to: state)
            #expect(!moved)
            #expect(machine.state == .idle)
        }
    }

    @Test(arguments: [SwitcherState.committing, .cancelling])
    func endingStatesOnlyLeadToIdle(_ state: SwitcherState) {
        let targets = Self.all.filter { SwitcherStateMachine.canTransition(from: state, to: $0) }
        #expect(targets == [.idle])
    }
}
