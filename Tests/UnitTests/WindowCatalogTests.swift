import CoreGraphics
import Foundation
import Testing
@testable import WinTab

@Suite struct WindowRecencyTests {
    let windows = (1...4).map { makeWindow(UInt64($0)) }

    @Test func mostRecentComesFirst() {
        var recency = WindowRecency()
        for id in [1, 2, 3, 1] { recency.touch(WindowID(rawValue: UInt64(id))) }
        #expect(recency.sorted(windows).map(\.id.rawValue) == [1, 3, 2, 4])
    }

    @Test func seedingRanksBelowRealUse() {
        var recency = WindowRecency()
        recency.touch(WindowID(rawValue: 4))
        recency.seed([3, 4, 1].map { WindowID(rawValue: $0) })
        #expect(recency.order.map(\.rawValue) == [4, 3, 1])
    }

    @Test func removalForgetsHistory() {
        var recency = WindowRecency()
        let id = WindowID(rawValue: 1)
        recency.touch(id)
        #expect(recency.lastActivated(id) != nil)
        recency.remove(id)
        #expect(recency.order.isEmpty && recency.lastActivated(id) == nil)
    }
}

@Suite struct WindowIdentityTests {
    var identities = WindowIdentityManager()

    private mutating func reconcile(_ windows: [DiscoveredWindow], dead: [String] = []) -> [UInt64] {
        identities.reconcile(pid: 1, discovered: windows, dead: Set(dead.map(WindowRef.init))).ids.map(\.rawValue)
    }

    @Test mutating func sameReferenceKeepsItsIdentity() {
        let first = reconcile([found("a"), found("b")])
        #expect(reconcile([found("b", title: "Renamed"), found("a")]) == first.reversed())
    }

    @Test mutating func replacedReferenceInheritsIdentity() {
        let first = reconcile([found("a", title: "Report")])
        #expect(reconcile([found("z", title: "Report")], dead: ["a"]) == first)
        #expect(identities.id(for: WindowRef("a")) == nil)
    }

    @Test mutating func ambiguousReplacementGetsANewIdentity() {
        let first = reconcile([found("a"), found("b")])
        let second = reconcile([found("y"), found("z")], dead: ["a", "b"])
        #expect(Set(first).isDisjoint(with: second))
    }

    @Test mutating func livingWindowIsNeverMerged() {
        let first = reconcile([found("a", title: "Report")])
        let second = reconcile([found("a", title: "Report"), found("z", title: "Report")])
        #expect(second[0] == first[0] && second[1] != first[0])
    }

    @Test mutating func untitledWindowsAreNotMatched() {
        let first = reconcile([found("a", title: "")])
        #expect(reconcile([found("z", title: "")], dead: ["a"]) != first)
    }
}

@Suite struct WindowCatalogTests {
    var catalog = WindowCatalog()
    let app = makeApp()

    private mutating func scan(
        listed: [String], unlisted: [String] = [], dead: [String] = [], tabs: [String] = [],
        epoch: Int? = nil, isComplete: Bool = true, now: Date = Date()
    ) {
        catalog.apply(AppScan(
            app: app, epoch: epoch ?? catalog.spaceEpoch, isComplete: isComplete,
            listed: listed.map { found($0, title: $0) }, unlisted: unlisted.map { found($0, title: $0) },
            backgroundTabs: Set(tabs.map(WindowRef.init)), dead: Set(dead.map(WindowRef.init))
        ), now: now)
    }

    private var reachable: [String] { catalog.windows.filter(\.isReachable).map(\.title).sorted() }

    @Test mutating func windowsOfOneAppAreSeparate() {
        scan(listed: ["a", "b", "c"])
        #expect(Set(catalog.windows.map(\.id)).count == 3)
    }

    @Test mutating func windowsOnAnotherSpaceAreKept() {
        scan(listed: ["a", "b"])
        catalog.spaceDidChange()
        scan(listed: ["b"], unlisted: ["a"])
        #expect(reachable == ["a", "b"])
        scan(listed: ["b"], unlisted: ["a"])
        #expect(reachable == ["a", "b"], "and stay on later scans")
    }

    @Test mutating func windowOrderedOutWithoutSpaceChangeIsDropped() {
        scan(listed: ["a", "b"])
        scan(listed: ["b"], unlisted: ["a"])
        #expect(reachable == ["b"])
        scan(listed: ["a", "b"])
        #expect(reachable == ["a", "b"], "reopened")
    }

    @Test mutating func scanRacingASpaceChangeIsForgiven() {
        let start = Date()
        scan(listed: ["a"], now: start)
        // The app already lists the new Space, but the announcement comes a moment later.
        scan(listed: ["b"], unlisted: ["a"], now: start)
        #expect(reachable == ["b"])
        catalog.spaceDidChange(now: start.addingTimeInterval(0.4))
        #expect(reachable == ["a", "b"])
    }

    @Test mutating func scanStartedBeforeASpaceChangeDoesNotCountForTheNewSpace() {
        catalog.spaceDidChange()
        scan(listed: ["a"], epoch: 0)
        scan(listed: ["b"], unlisted: ["a"])
        #expect(reachable == ["a", "b"])
    }

    @Test mutating func backgroundTabsAreNotSeparateWindows() {
        scan(listed: ["a"])
        catalog.spaceDidChange()
        scan(listed: ["b"], unlisted: ["a"], tabs: ["a"])
        #expect(reachable == ["b"])
    }

    @Test mutating func unresponsiveAppKeepsItsWindows() {
        scan(listed: ["a"])
        scan(listed: [], isComplete: false)
        #expect(reachable == ["a"])
    }

    @Test mutating func destroyedWindowsAndTerminatedAppsDisappear() {
        scan(listed: ["a", "b", "c"])
        catalog.touch(catalog.id(for: WindowRef("a"))!)
        scan(listed: ["b", "c"], dead: ["a"])
        #expect(reachable == ["b", "c"])
        #expect(catalog.recency.order.isEmpty)
        catalog.removeWindow(ref: WindowRef("b"))
        #expect(reachable == ["c"])
        catalog.removeApp(pid: app.pid)
        #expect(catalog.windows.isEmpty && catalog.refs(pid: app.pid).isEmpty)
    }

    @Test mutating func lifecycleFlagsUpdateInPlace() {
        scan(listed: ["a"])
        catalog.setMinimized(true, ref: WindowRef("a"))
        catalog.setHidden(true, pid: app.pid)
        #expect(catalog.windows[0].isMinimized && catalog.windows[0].app.isHidden)
    }
}

@Suite struct WindowFilterTests {
    let filter = WindowFilterEngine()

    private func reason(_ window: WindowInfo, _ settings: WindowFilterSettings = .init()) -> IneligibilityReason? {
        if case .ineligible(let reason) = filter.evaluate(window, settings: settings) { return reason }
        return nil
    }

    @Test func standardWindowsAndDialogsAreEligible() {
        #expect(reason(makeWindow(1)) == nil)
        #expect(reason(makeWindow(1, subrole: "AXDialog")) == nil)
        #expect(reason(makeWindow(1, title: "")) == nil)
    }

    @Test(arguments: ["AXFloatingWindow", "AXSystemDialog", "AXSystemFloatingWindow"])
    func panelsAreNot(_ subrole: String) {
        #expect(reason(makeWindow(1, subrole: subrole)) == .utilityPanel)
    }

    @Test func systemProcessesAreNot() {
        #expect(reason(makeWindow(1, app: makeApp(bundleID: "com.apple.dock"))) == .systemProcess)
    }

    @Test func nonWindowElementsAreNot() {
        var desktop = makeWindow(1)
        desktop.role = "AXScrollArea"
        #expect(reason(desktop) == .notAWindow)
    }

    @Test func backgroundAndMenuBarAppsAreExcluded() {
        let agent = makeApp(isRegular: false)
        #expect(reason(makeWindow(1, app: agent)) == .backgroundProcess)
        #expect(reason(makeWindow(1, app: agent, subrole: "AXDialog")) == .backgroundProcess)
    }

    @Test func unlabelledWindowsMustLookLikeWindows() {
        #expect(reason(makeWindow(1, subrole: nil)) == nil)
        #expect(reason(makeWindow(1, title: "", subrole: "AXUnknown")) == .utilityPanel)
        #expect(reason(makeWindow(1, subrole: "AXUnknown", size: CGSize(width: 120, height: 24))) == .utilityPanel)
        var game = makeWindow(1, title: "", subrole: nil)
        game.isFullscreen = true
        #expect(reason(game) == nil)
    }

    @Test func tinyWindowsAreNot() {
        #expect(reason(makeWindow(1, size: CGSize(width: 1, height: 1))) == .tooSmall)
    }

    @Test func settingsDecideOnMinimizedHiddenAndExcluded() {
        var window = makeWindow(1)
        window.isMinimized = true
        #expect(reason(window) == nil)
        #expect(reason(window, .init(includeMinimized: false)) == .minimized)

        let hidden = makeWindow(1, app: makeApp(isHidden: true))
        #expect(reason(hidden) == nil)
        #expect(reason(hidden, .init(includeHidden: false)) == .appHidden)

        #expect(reason(makeWindow(1), .init(excludedBundleIDs: ["com.example.app"])) == .excludedByUser)
    }

    @Test func rulesAreExtensible() {
        var custom = filter
        custom.rules.append { window, _ in window.title.hasPrefix("Private") ? .excludedByUser : nil }
        #expect(custom.evaluate(makeWindow(1, title: "Private tab"), settings: .init()) == .ineligible(.excludedByUser))
    }
}
