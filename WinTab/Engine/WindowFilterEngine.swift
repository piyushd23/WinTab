import CoreGraphics
import Foundation

struct WindowFilterSettings: Equatable {
    var includeMinimized = true
    var includeHidden = true
    var excludedBundleIDs: Set<String> = []
}

/// Decides which windows belong in the switcher. Rules run in order and the first objection
/// wins; add behaviour by adding a rule.
struct WindowFilterEngine {
    typealias Rule = (WindowInfo, WindowFilterSettings) -> IneligibilityReason?

    var rules: [Rule] = Self.defaultRules

    func evaluate(_ window: WindowInfo, settings: WindowFilterSettings) -> Eligibility {
        for rule in rules {
            if let reason = rule(window, settings) { return .ineligible(reason) }
        }
        return .eligible
    }

    static let systemBundleIDs: Set<String> = [
        "com.apple.dock", "com.apple.WindowManager", "com.apple.controlcenter",
        "com.apple.notificationcenterui", "com.apple.Spotlight", "com.apple.loginwindow",
        "com.apple.systemuiserver", "com.apple.wallpaper.agent", "com.apple.TextInputMenuAgent",
        "com.apple.ScreenSaver.Engine",
    ]

    /// Below this, a window without a standard subrole is a tooltip, badge or helper surface.
    static let minimumUnlabelledSize = CGSize(width: 160, height: 120)
    static let minimumSize = CGSize(width: 50, height: 50)

    static let defaultRules: [Rule] = [
        { window, _ in
            window.app.bundleID.map(systemBundleIDs.contains) == true ? .systemProcess : nil
        },
        { window, _ in window.role == "AXWindow" ? nil : .notAWindow },
        { window, _ in window.isReachable ? nil : .unreachable },
        subroleRule,
        { window, _ in
            guard !window.isMinimized, let size = window.frame?.size else { return nil }
            return size.width < minimumSize.width || size.height < minimumSize.height ? .tooSmall : nil
        },
        { window, settings in
            window.app.bundleID.map(settings.excludedBundleIDs.contains) == true ? .excludedByUser : nil
        },
        { window, settings in window.isMinimized && !settings.includeMinimized ? .minimized : nil },
        { window, settings in window.app.isHidden && !settings.includeHidden ? .appHidden : nil },
    ]

    private static func subroleRule(_ window: WindowInfo, _: WindowFilterSettings) -> IneligibilityReason? {
        if window.subrole == "AXStandardWindow" { return nil }
        // Menu-bar and background apps only contribute proper windows.
        guard window.app.isRegular else { return .backgroundProcess }

        switch window.subrole {
        case "AXDialog":
            return nil
        case nil, "", "AXUnknown":
            // Games, cross-platform toolkits and some Adobe apps never label their windows.
            // Accept those that look like real windows.
            if window.isFullscreen { return nil }
            guard !window.title.isEmpty, let size = window.frame?.size else { return .utilityPanel }
            return size.width >= minimumUnlabelledSize.width && size.height >= minimumUnlabelledSize.height
                ? nil : .utilityPanel
        default:
            return .utilityPanel
        }
    }
}
