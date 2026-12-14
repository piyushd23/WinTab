import AppKit
import Carbon.HIToolbox

/// Finds out who already uses a global shortcut, as far as macOS tells.
/// Shortcuts registered privately by other apps cannot be discovered.
enum SystemShortcuts {
    private static let wellKnown: [String: String] = [
        "command+tab": "the macOS app switcher",
        "shift+command+tab": "the macOS app switcher",
        "command+`": "macOS (cycle through an app’s windows)",
        "command+q": "Quit in every app",
        "command+w": "Close in every app",
        "command+c": "Copy in every app",
        "command+v": "Paste in every app",
        "command+x": "Cut in every app",
        "command+z": "Undo in every app",
        "command+a": "Select All in every app",
        "command+s": "Save in most apps",
        "command+n": "New in most apps",
        "command+t": "New Tab in most apps",
    ]

    @MainActor
    static func owner(of shortcut: Shortcut) -> String? {
        if let owner = wellKnown[shortcut.stringValue] { return owner }
        return enabledHotKeys().contains(shortcut) ? "a macOS keyboard shortcut" : nil
    }

    /// The shortcuts enabled in System Settings > Keyboard.
    @MainActor
    static func enabledHotKeys() -> Set<Shortcut> {
        var array: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&array) == noErr,
              let entries = array?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return Set(entries.compactMap { entry in
            guard entry[kHISymbolicHotKeyEnabled as String] as? Bool == true,
                  let code = entry[kHISymbolicHotKeyCode as String] as? Int,
                  let flags = entry[kHISymbolicHotKeyModifiers as String] as? Int,
                  let keyCode = UInt16(exactly: code) else { return nil }
            return Shortcut(keyCode: keyCode, modifiers: ModifierSet(carbon: flags))
        })
    }
}

extension ModifierSet {
    init(carbon flags: Int) {
        self = []
        if flags & controlKey != 0 { insert(.control) }
        if flags & optionKey != 0 { insert(.option) }
        if flags & shiftKey != 0 { insert(.shift) }
        if flags & cmdKey != 0 { insert(.command) }
    }
}

extension Shortcut {
    /// For display, using the label the key has on the current keyboard layout.
    @MainActor
    var displayString: String {
        modifiers.symbols + keyLabel
    }

    @MainActor
    private var keyLabel: String {
        if let special = KeyCode.special[keyCode] { return special.symbol }
        return Self.character(for: keyCode)?.uppercased() ?? KeyCode.name(of: keyCode).uppercased()
    }

    @MainActor
    static func keyCode(producing letter: String) -> UInt16? {
        KeyCode.ansi.keys.first { character(for: $0)?.lowercased() == letter }
    }

    @MainActor
    private static func character(for keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { buffer -> OSStatus in
            guard let layout = buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return OSStatus(paramErr) }
            return UCKeyTranslate(
                layout, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length, &characters
            )
        }
        let text = String(utf16CodeUnits: characters, count: length)
        return status == noErr && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? text : nil
    }
}
