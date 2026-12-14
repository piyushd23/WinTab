import AppKit
import ApplicationServices
import Foundation
import Testing
@testable import WinTab

// Carbon has an unrelated type of the same name.
private typealias WindowRef = WinTab.WindowRef

/// These drive real windows and the real keyboard, so they only run when asked for
/// (scripts/test.sh --integration) and when the calling app has Accessibility permission.
private let canRun = ProcessInfo.processInfo.environment["WINTAB_INTEGRATION"] == "1" && AXIsProcessTrusted()

@Suite(.serialized, .enabled(if: canRun, "Needs --integration and Accessibility permission"))
final class LiveSystemTests {
    private let process = Process()
    private let app: NSRunningApplication

    init() throws {
        // The fixture is built next to the test bundle.
        var directory = Bundle(for: LiveSystemTests.self).bundleURL
        while !FileManager.default.fileExists(atPath: directory.appendingPathComponent("FixtureApp").path) {
            try #require(directory.path != "/", "FixtureApp not found")
            directory.deleteLastPathComponent()
        }
        process.executableURL = directory.appendingPathComponent("FixtureApp")
        try process.run()
        let pid = process.processIdentifier
        app = try #require(Self.wait { NSRunningApplication(processIdentifier: pid) })
        try #require(Self.wait { Self.scan(pid).listed.count >= 4 ? true : nil } ?? false, "fixture windows did not appear")
    }

    deinit { process.terminate() }

    private static func wait<T>(_ condition: () -> T?) -> T? {
        for _ in 0..<100 {
            if let value = condition() { return value }
            usleep(50_000)
        }
        return nil
    }

    private static func scan(_ pid: pid_t, known: [WindowRef] = []) -> AppScan {
        let app = AppDescriptor(pid: pid, bundleID: nil, name: "Fixture", isRegular: true, isHidden: false)
        return WindowScanner.scan(app, known: known, epoch: 0)
    }

    private var pid: pid_t { process.processIdentifier }

    private func window(_ title: String) throws -> AXElement {
        try #require(Self.scan(pid).listed.first { $0.title == title }?.ref.axElement)
    }

    private func activate(_ window: AXElement) -> ActivationResult {
        WindowActivationService.perform(window, app: app, raisesAll: false) { false }
    }

    @Test func discoversEachWindowAndFiltersThePalette() {
        var catalog = WindowCatalog()
        catalog.apply(Self.scan(pid))
        let eligible = catalog.windows.filter { WindowFilterEngine().evaluate($0, settings: .init()) == .eligible }
        #expect(eligible.map(\.title).sorted() == ["Fixture 1", "Fixture 2", "Fixture 3"])
    }

    @Test func activatesTheChosenWindow() throws {
        for title in ["Fixture 1", "Fixture 3", "Fixture 2"] {
            let target = try window(title)
            #expect(activate(target) == .activated)
            #expect(Self.scan(pid).focused == WindowRef(target))
        }
    }

    @Test func restoresAMinimizedWindow() throws {
        let target = try window("Fixture 2")
        target.set(kAXMinimizedAttribute, true)
        #expect(Self.wait { target.bool(kAXMinimizedAttribute) == true ? true : nil } != nil)
        #expect(activate(target) == .activated)
        #expect(target.bool(kAXMinimizedAttribute) == false)
    }

    @Test func unhidesAHiddenApp() throws {
        let target = try window("Fixture 1")
        AXElement.application(pid).set(kAXHiddenAttribute, true)
        usleep(500_000)
        #expect(activate(target) == .activated)
        #expect(AXElement.application(pid).bool(kAXHiddenAttribute) == false)
    }

    @Test func closedWindowIsReportedGone() throws {
        let target = try window("Fixture 3")
        kill(pid, SIGUSR1)
        #expect(Self.wait { Self.scan(self.pid).listed.contains { $0.title == "Fixture 3" } ? nil : true } != nil)

        var catalog = WindowCatalog()
        catalog.apply(AppScan(app: makeDescriptor(), epoch: 0, listed: [DiscoveredWindow(ref: WindowRef(target), title: "Fixture 3")]))
        catalog.apply(Self.scan(pid, known: [WindowRef(target)]))
        #expect(!catalog.windows.contains { $0.title == "Fixture 3" && $0.isReachable })
    }

    private func makeDescriptor() -> AppDescriptor {
        AppDescriptor(pid: pid, bundleID: nil, name: "Fixture", isRegular: true, isHidden: false)
    }

    @MainActor
    @Test func eventTapTurnsKeysIntoCommands() async throws {
        let keyboard = KeyboardShortcutManager()
        var actions: [KeyboardCommand.Action] = []
        keyboard.onCommand = { actions.append($0.action) }
        // An unlikely shortcut, so a running copy of the app does not react as well.
        var configuration = ShortcutConfiguration.default
        configuration.open = Shortcut(string: "control+option+command+f19")!
        configuration.next = Shortcut(string: "f19")!
        configuration.previous = Shortcut(string: "shift+f19")!
        keyboard.start(configuration: configuration)
        defer { keyboard.stop() }
        #expect(keyboard.status == .running)

        let held: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand]
        let source = CGEventSource(stateID: .combinedSessionState)
        func post(_ key: CGKeyCode, down: Bool, _ flags: CGEventFlags) {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cgSessionEventTap)
        }
        post(58, down: true, held)
        for flags in [held, held, held.union(.maskShift)] {
            post(80, down: true, flags)
            post(80, down: false, flags)
        }
        post(58, down: false, [])
        for _ in 0..<40 where actions.count < 4 { try await Task.sleep(nanoseconds: 25_000_000) }
        #expect(actions == [.open(backward: false), .next, .previous, .releaseModifiers])
    }
}
