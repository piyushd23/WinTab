import Foundation

struct ModifierSet: OptionSet, Hashable, Sendable {
    let rawValue: UInt8

    static let control = ModifierSet(rawValue: 1 << 0)
    static let option = ModifierSet(rawValue: 1 << 1)
    static let shift = ModifierSet(rawValue: 1 << 2)
    static let command = ModifierSet(rawValue: 1 << 3)

    /// Names and symbols in the order macOS displays them.
    static let ordered: [(modifier: ModifierSet, name: String, symbol: String)] = [
        (.control, "control", "⌃"),
        (.option, "option", "⌥"),
        (.shift, "shift", "⇧"),
        (.command, "command", "⌘"),
    ]

    var symbols: String {
        Self.ordered.filter { contains($0.modifier) }.map(\.symbol).joined()
    }
}

/// A key plus modifiers. Stored as readable text such as `option+tab`.
struct Shortcut: Hashable, Sendable {
    var keyCode: UInt16
    var modifiers: ModifierSet

    init(keyCode: UInt16, modifiers: ModifierSet = []) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Parses text such as `option+tab`, `cmd+shift+k` or `control+key:110`.
    init?(string: String) {
        let parts = string.lowercased().split(separator: "+", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard let keyName = parts.last, let keyCode = KeyCode.code(named: keyName) else { return nil }

        var modifiers: ModifierSet = []
        for part in parts.dropLast() {
            switch part {
            case "control", "ctrl": modifiers.insert(.control)
            case "option", "opt", "alt": modifiers.insert(.option)
            case "shift": modifiers.insert(.shift)
            case "command", "cmd": modifiers.insert(.command)
            default: return nil
            }
        }
        self.init(keyCode: keyCode, modifiers: modifiers)
    }

    var stringValue: String {
        let names = ModifierSet.ordered.filter { modifiers.contains($0.modifier) }.map(\.name)
        return (names + [KeyCode.name(of: keyCode)]).joined(separator: "+")
    }
}

extension Shortcut: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let shortcut = Shortcut(string: string) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid shortcut: \(string)")
        }
        self = shortcut
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(stringValue)
    }
}
