import CoreGraphics
import Foundation
import Testing
@testable import WinTab

@MainActor
@Suite(.serialized) final class PreferencesTests {
    private let suiteName = "WinTabTests"
    private let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    @Test func survivesARestart() {
        let manager = PreferencesManager(defaults: defaults)
        manager.values.theme = .dark
        manager.values.excludedBundleIDs = ["com.example.app"]
        manager.values.shortcuts.open = Shortcut(string: "control+`")!
        #expect(PreferencesManager(defaults: defaults).values == manager.values)

        manager.restoreDefaults()
        #expect(PreferencesManager(defaults: defaults).values == Preferences())
    }

    @Test func missingAndUnreadableValuesFallBackIndividually() throws {
        let json = #"{"theme":"dark","size":"gigantic","futureSetting":1}"#
        let preferences = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))
        #expect(preferences.theme == .dark)
        #expect(preferences.size == .medium)
        #expect(preferences.isEnabled)
    }

    @Test func unusableShortcutsAreReplaced() throws {
        let json = #"{"shortcuts":{"open":"tab","next":"tab","previous":"shift+tab","cancel":"escape","confirm":"return"}}"#
        let preferences = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))
        #expect(preferences.shortcuts == .default)
    }

    @Test func firstLaunchIsReportedOnce() {
        let manager = PreferencesManager(defaults: defaults)
        #expect(manager.consumeFirstLaunch())
        #expect(!manager.consumeFirstLaunch())
    }
}

@Suite struct SwitcherLayoutTests {
    static let screens = [CGSize(width: 1280, height: 775), CGSize(width: 3440, height: 1400), CGSize(width: 900, height: 1400)]

    @Test(arguments: [0, 1, 2, 5, 12, 40, 150], screens)
    func alwaysFitsTheScreen(_ count: Int, _ screen: CGSize) {
        let aspects = (0..<count).map { [1.6, 0.5, 3.2, 1][$0 % 4] as CGFloat }
        for style in SwitcherLayoutStyle.allCases {
            for size in SwitcherSize.allCases {
                for density in SwitcherDensity.allCases {
                    var options = SwitcherLayout.Options()
                    (options.style, options.size, options.density) = (style, size, density)
                    let layout = SwitcherLayout(aspects: aspects, options: options, available: screen)
                    #expect(layout.panelSize.width <= screen.width && layout.panelSize.height <= screen.height)
                    #expect(layout.rows.flatMap { Array($0) } == Array(0..<count))
                    #expect(layout.cardFrames.count == count)
                }
            }
        }
    }

    @Test func previewsFollowTheShapeOfTheWindow() {
        let layout = SwitcherLayout(aspects: [1, 1.6], options: .init(), available: Self.screens[0])
        #expect(layout.rows == [0..<2])
        #expect(layout.cardSizes[0].width < layout.cardSizes[1].width)
        #expect(layout.cardSizes[0].height == layout.cardSizes[1].height)
    }
}

@Suite struct WindowSurfaceTests {
    let frame = CGRect(x: 0, y: 0, width: 800, height: 600)

    private func surface(_ title: String, pid: pid_t = 100, x: CGFloat = 0) -> WindowSurface {
        WindowSurface(pid: pid, title: title, frame: frame.offsetBy(dx: x, dy: 0))
    }

    @Test func matchesByFrameThenTitle() {
        let a = makeWindow(1, title: "A"), b = makeWindow(2, title: "B")
        let match = WindowSurface.match([a, b], to: [surface("B"), surface("A"), surface("A", x: 300), surface("A", pid: 7)])
        #expect(match == [a.id: 1, b.id: 0])
    }

    @Test func staleTitleIsFineWhenThePlaceIsUnique() {
        let window = makeWindow(1, title: "New title")
        #expect(WindowSurface.match([window], to: [surface("Old title")]) == [window.id: 0])
    }

    /// Seen with Brave and Claude: an off-screen window with the same owner and frame.
    @Test(arguments: ["", "News", "News - Brave", "Something else"])
    func invisibleTwinIsIgnored(_ title: String) {
        let window = makeWindow(1, title: "News - Brave")
        for twinTitle in ["", title] {
            let twin = WindowSurface(pid: 100, title: twinTitle, frame: frame, isOnScreen: false)
            #expect(WindowSurface.match([window], to: [twin, surface(title)]) == [window.id: 1])
        }
    }

    @Test func browserWindowsInTheSamePlaceAreToldApartByTitle() {
        let a = makeWindow(1, title: "News - Brave"), b = makeWindow(2, title: "Mail - Brave")
        #expect(WindowSurface.match([a, b], to: [surface("Mail"), surface("News")]) == [a.id: 1, b.id: 0])
    }

    @Test func oneSurfaceIsNeverSharedByTwoWindows() {
        let a = makeWindow(1, title: "A"), b = makeWindow(2, title: "B")
        #expect(WindowSurface.match([a, b], to: [surface("")]).isEmpty)
    }

    @Test func ambiguousWindowsGetNoPreview() {
        #expect(WindowSurface.match([makeWindow(1, title: "A")], to: [surface("A"), surface("A")]).isEmpty)
        #expect(WindowSurface.match([makeWindow(1, title: "A")], to: [surface("B"), surface("C")]).isEmpty)
    }
}
