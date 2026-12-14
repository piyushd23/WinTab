import Foundation

enum ShortcutAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case open, next, previous, cancel, confirm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .open: return "Open switcher"
        case .next: return "Next window"
        case .previous: return "Previous window"
        case .cancel: return "Cancel"
        case .confirm: return "Switch to selected"
        }
    }
}

enum ShortcutIssue: Equatable {
    /// The opening shortcut needs Control, Option or Command: holding it keeps the switcher open.
    case needsModifier
    case duplicate(ShortcutAction)
    case reservedForNavigation
    /// Something else already uses it. The user may still insist.
    case systemConflict(String)

    var isBlocking: Bool {
        if case .systemConflict = self { return false }
        return true
    }

    var message: String {
        switch self {
        case .needsModifier:
            return "Include Control, Option or Command. Holding it keeps the switcher open."
        case .duplicate(let action):
            return "Already used for “\(action.title)”."
        case .reservedForNavigation:
            return "Arrow keys always move the selection."
        case .systemConflict(let owner):
            return "Already used by \(owner). WinTab would take it over."
        }
    }
}

/// The user's shortcuts. `open` works everywhere; the others apply only while the switcher is
/// open, when the opening modifiers are being held and are therefore ignored in comparisons.
struct ShortcutConfiguration: Equatable, Codable, Sendable {
    var open = Shortcut(keyCode: KeyCode.tab, modifiers: .option)
    var next = Shortcut(keyCode: KeyCode.tab)
    var previous = Shortcut(keyCode: KeyCode.tab, modifiers: .shift)
    var cancel = Shortcut(keyCode: KeyCode.escape)
    var confirm = Shortcut(keyCode: KeyCode.returnKey)

    static let `default` = ShortcutConfiguration()

    subscript(action: ShortcutAction) -> Shortcut {
        get {
            switch action {
            case .open: return open
            case .next: return next
            case .previous: return previous
            case .cancel: return cancel
            case .confirm: return confirm
            }
        }
        set {
            switch action {
            case .open: open = newValue
            case .next: next = newValue
            case .previous: previous = newValue
            case .cancel: cancel = newValue
            case .confirm: confirm = newValue
            }
        }
    }

    /// Modifiers that keep the switcher open. Releasing any of them commits.
    /// Shift is left out because it commonly reverses direction.
    var holdModifiers: ModifierSet { open.modifiers.subtracting(.shift) }

    /// The shortcut as seen while the hold modifiers are down.
    func inSession(_ shortcut: Shortcut) -> Shortcut {
        Shortcut(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers.subtracting(holdModifiers))
    }

    /// Problems with assigning `shortcut` to `action`, blocking ones first.
    /// `systemOwner` names whatever already uses a global shortcut.
    func issues(
        assigning shortcut: Shortcut, to action: ShortcutAction,
        systemOwner: (Shortcut) -> String? = { _ in nil }
    ) -> [ShortcutIssue] {
        var candidate = self
        candidate[action] = shortcut
        var issues: [ShortcutIssue] = []

        if action == .open, candidate.holdModifiers.isEmpty { issues.append(.needsModifier) }
        if KeyCode.arrows.contains(shortcut.keyCode) { issues.append(.reservedForNavigation) }

        let effective = candidate.inSession(shortcut)
        for other in ShortcutAction.allCases where other != action {
            // Pressing the opening key again means "next", so those two may coincide.
            if Set([action, other]) == [.open, .next] { continue }
            if candidate.inSession(candidate[other]) == effective { issues.append(.duplicate(other)) }
        }
        if action == .open, let owner = systemOwner(shortcut) { issues.append(.systemConflict(owner)) }
        return issues
    }

    /// Whether the stored combination is usable as a whole; guards against edited defaults.
    var isValid: Bool {
        ShortcutAction.allCases.allSatisfy { issues(assigning: self[$0], to: $0).isEmpty }
    }
}
