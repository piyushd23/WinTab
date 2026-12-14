import Foundation

enum AppTheme: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: Self { self }
    var title: String { rawValue.capitalized }
}

enum SwitcherLayoutStyle: String, Codable, CaseIterable, Identifiable {
    case previews, grid, horizontal
    var id: Self { self }
    var title: String {
        switch self {
        case .previews: return "Window previews"
        case .grid: return "Title grid"
        case .horizontal: return "Icon row"
        }
    }
}

enum SwitcherDensity: String, Codable, CaseIterable, Identifiable {
    case compact, comfortable
    var id: Self { self }
    var title: String { rawValue.capitalized }
}

enum SwitcherSize: String, Codable, CaseIterable, Identifiable {
    case small, medium, large
    var id: Self { self }
    var title: String { rawValue.capitalized }
}

enum DisplayPlacement: String, Codable, CaseIterable, Identifiable {
    case activeWindow, pointer, primary
    var id: Self { self }
    var title: String {
        switch self {
        case .activeWindow: return "Active display"
        case .pointer: return "Display with pointer"
        case .primary: return "Primary display"
        }
    }
}

enum WindowSortOrder: String, Codable, CaseIterable, Identifiable {
    case recentlyUsed, application
    var id: Self { self }
    var title: String {
        switch self {
        case .recentlyUsed: return "Most recently used"
        case .application: return "Grouped by application"
        }
    }
}

enum ActivationBehavior: String, Codable, CaseIterable, Identifiable {
    case selectedWindow, allAppWindows
    var id: Self { self }
    var title: String {
        switch self {
        case .selectedWindow: return "Selected window only"
        case .allAppWindows: return "All of the app’s windows"
        }
    }
}

struct Preferences: Equatable, Codable {
    var isEnabled = true
    var startsInMenuBar = true
    var showsMenuBarIcon = true
    var checksForUpdates = true

    var shortcuts = ShortcutConfiguration.default

    var theme = AppTheme.system
    var style = SwitcherLayoutStyle.previews
    var density = SwitcherDensity.comfortable
    var size = SwitcherSize.medium
    var placement = DisplayPlacement.activeWindow

    var includesMinimized = true
    var includesHidden = true
    var showsWindowTitles = true
    var showsAppNames = true
    var sortOrder = WindowSortOrder.recentlyUsed
    var activation = ActivationBehavior.selectedWindow

    var excludedBundleIDs: Set<String> = []

    var filterSettings: WindowFilterSettings {
        WindowFilterSettings(
            includeMinimized: includesMinimized,
            includeHidden: includesHidden,
            excludedBundleIDs: excludedBundleIDs
        )
    }
}

extension Preferences {
    /// Reads each value on its own, so one missing or unreadable setting (after an update, say)
    /// falls back to its default without losing the rest.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, into value: inout T) {
            if let stored = try? container.decode(T.self, forKey: key) { value = stored }
        }
        self.init()
        read(.isEnabled, into: &isEnabled)
        read(.startsInMenuBar, into: &startsInMenuBar)
        read(.showsMenuBarIcon, into: &showsMenuBarIcon)
        read(.checksForUpdates, into: &checksForUpdates)
        read(.shortcuts, into: &shortcuts)
        read(.theme, into: &theme)
        read(.style, into: &style)
        read(.density, into: &density)
        read(.size, into: &size)
        read(.placement, into: &placement)
        read(.includesMinimized, into: &includesMinimized)
        read(.includesHidden, into: &includesHidden)
        read(.showsWindowTitles, into: &showsWindowTitles)
        read(.showsAppNames, into: &showsAppNames)
        read(.sortOrder, into: &sortOrder)
        read(.activation, into: &activation)
        read(.excludedBundleIDs, into: &excludedBundleIDs)
        if !shortcuts.isValid { shortcuts = .default }
    }
}
