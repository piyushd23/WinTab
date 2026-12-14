import Combine
import Foundation

/// The single source of truth for settings. Everything else observes `values`.
///
/// Launch at login is deliberately absent: macOS owns that state (see `LoginItemManager`).
@MainActor
final class PreferencesManager: ObservableObject {
    @Published var values: Preferences {
        didSet { if values != oldValue { save() } }
    }

    private static let key = "preferences"
    private static let launchedKey = "hasLaunchedBefore"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        values = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
    }

    /// True once, on the first call ever.
    func consumeFirstLaunch() -> Bool {
        guard !defaults.bool(forKey: Self.launchedKey) else { return false }
        defaults.set(true, forKey: Self.launchedKey)
        return true
    }

    func restoreDefaults() {
        values = Preferences()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(values) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
