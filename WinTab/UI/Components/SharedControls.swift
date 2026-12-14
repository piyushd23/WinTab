import SwiftUI

extension PreferencesManager {
    /// Shorthand for binding a control to one setting.
    func binding<T>(_ keyPath: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { self.values[keyPath: keyPath] }, set: { self.values[keyPath: keyPath] = $0 })
    }
}

extension LoginItemManager {
    var binding: Binding<Bool> {
        Binding(get: { self.isEnabled }, set: { self.setEnabled($0) })
    }
}

/// A picker over all cases of a setting.
struct OptionPicker<Option: Hashable & CaseIterable & Identifiable>: View where Option.AllCases: RandomAccessCollection {
    let label: String
    @Binding var selection: Option
    let title: KeyPath<Option, String>

    init(_ label: String, selection: Binding<Option>, title: KeyPath<Option, String>) {
        self.label = label
        _selection = selection
        self.title = title
    }

    var body: some View {
        Picker(label, selection: $selection) {
            ForEach(Option.allCases) { Text($0[keyPath: title]).tag($0) }
        }
    }
}

enum AppInfo {
    static let name = "WinTab"

    static var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    }

    static var version: String {
        let version = shortVersion
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        return build.map { "\(version) (\($0))" } ?? version
    }
}

/// One line describing whether switching works right now, and why not.
enum SwitcherAvailability: Equatable {
    case on, off, needsPermission, tapFailed

    @MainActor
    init(preferences: PreferencesManager, permissions: PermissionManager, keyboard: KeyboardShortcutManager) {
        if !permissions.isTrusted {
            self = .needsPermission
        } else if !preferences.values.isEnabled {
            self = .off
        } else {
            self = keyboard.status == .failed ? .tapFailed : .on
        }
    }

    var message: String {
        switch self {
        case .on: return "On"
        case .off: return "Off"
        case .needsPermission: return "Needs Accessibility access"
        case .tapFailed: return "Keyboard monitoring failed"
        }
    }
}
