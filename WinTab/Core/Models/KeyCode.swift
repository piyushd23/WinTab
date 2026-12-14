import Foundation

/// Virtual key codes and their layout-independent names.
enum KeyCode {
    static let returnKey: UInt16 = 36
    static let tab: UInt16 = 48
    static let escape: UInt16 = 53
    static let keypadEnter: UInt16 = 76
    static let leftArrow: UInt16 = 123
    static let rightArrow: UInt16 = 124
    static let downArrow: UInt16 = 125
    static let upArrow: UInt16 = 126

    static let arrows: Set<UInt16> = [leftArrow, rightArrow, downArrow, upArrow]

    /// Names for keys whose label does not depend on the keyboard layout, with display symbols.
    static let special: [UInt16: (name: String, symbol: String)] = [
        tab: ("tab", "⇥ Tab"), returnKey: ("return", "↩ Return"), escape: ("escape", "⎋ Esc"),
        keypadEnter: ("enter", "⌤ Enter"), 49: ("space", "Space"), 51: ("delete", "⌫"),
        117: ("forwarddelete", "⌦"), 115: ("home", "↖"), 119: ("end", "↘"),
        116: ("pageup", "⇞"), 121: ("pagedown", "⇟"),
        leftArrow: ("left", "←"), rightArrow: ("right", "→"), downArrow: ("down", "↓"), upArrow: ("up", "↑"),
        122: ("f1", "F1"), 120: ("f2", "F2"), 99: ("f3", "F3"), 118: ("f4", "F4"), 96: ("f5", "F5"),
        97: ("f6", "F6"), 98: ("f7", "F7"), 100: ("f8", "F8"), 101: ("f9", "F9"), 109: ("f10", "F10"),
        103: ("f11", "F11"), 111: ("f12", "F12"), 105: ("f13", "F13"), 107: ("f14", "F14"),
        113: ("f15", "F15"), 106: ("f16", "F16"), 64: ("f17", "F17"), 79: ("f18", "F18"),
        80: ("f19", "F19"), 90: ("f20", "F20"),
    ]

    /// Keys named after their position on a US (ANSI) keyboard.
    static let ansi: [UInt16: String] = [
        0: "a", 11: "b", 8: "c", 2: "d", 14: "e", 3: "f", 5: "g", 4: "h", 34: "i", 38: "j", 40: "k",
        37: "l", 46: "m", 45: "n", 31: "o", 35: "p", 12: "q", 15: "r", 1: "s", 17: "t", 32: "u",
        9: "v", 13: "w", 7: "x", 16: "y", 6: "z",
        29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9",
        50: "`", 27: "-", 24: "=", 33: "[", 30: "]", 42: "\\", 41: ";", 39: "'", 43: ",", 47: ".", 44: "/",
    ]

    private static let codesByName: [String: UInt16] = {
        var codes: [String: UInt16] = ["esc": escape]
        for (code, entry) in special { codes[entry.name] = code }
        for (code, name) in ansi { codes[name] = code }
        return codes
    }()

    static func code(named name: String) -> UInt16? {
        if let code = codesByName[name] { return code }
        guard name.hasPrefix("key:") else { return nil }
        return UInt16(name.dropFirst(4))
    }

    static func name(of code: UInt16) -> String {
        special[code]?.name ?? ansi[code] ?? "key:\(code)"
    }
}
