import Foundation

/// Turns raw key events into switcher commands and decides which events to swallow.
///
/// A plain value type with no system calls: it runs inside the event-tap callback, where it must
/// answer in microseconds, and is tested without a keyboard.
struct ShortcutInterpreter {
    enum Event: Equatable {
        case keyDown(keyCode: UInt16, modifiers: ModifierSet, isRepeat: Bool)
        case keyUp(keyCode: UInt16)
        case modifiersChanged(ModifierSet)
    }

    struct Output: Equatable {
        var consumesEvent = false
        var command: KeyboardCommand?
        var recorded: Shortcut?

        static let ignored = Output()
        static let swallowed = Output(consumesEvent: true)
    }

    var configuration = ShortcutConfiguration.default
    /// While true, the next key press is captured for the shortcut recorder instead of acted on.
    var isRecording = false
    /// The keys labelled Q and W on the current keyboard layout.
    var quitKey: UInt16 = 12
    var closeKey: UInt16 = 13

    private(set) var activeToken: UInt64?
    private var lastToken: UInt64 = 0
    /// Keys whose press was swallowed, so that their repeats and release are swallowed as well.
    private var swallowedKeys: Set<UInt16> = []

    mutating func handle(_ event: Event) -> Output {
        switch event {
        case .modifiersChanged(let modifiers):
            return modifiersChanged(modifiers)
        case .keyUp(let keyCode):
            return swallowedKeys.remove(keyCode) == nil ? .ignored : .swallowed
        case .keyDown(let keyCode, let modifiers, let isRepeat):
            let output = keyDown(keyCode, modifiers, isRepeat)
            if output.consumesEvent {
                swallowedKeys.insert(keyCode)
            } else {
                swallowedKeys.remove(keyCode)
            }
            return output
        }
    }

    /// Ends the session if it is still `token`; a newer one is left alone.
    mutating func endSession(_ token: UInt64) {
        if activeToken == token { activeToken = nil }
    }

    /// Ends any session and returns the command that tells the engine.
    mutating func abort() -> KeyboardCommand? {
        swallowedKeys = []
        isRecording = false
        return end(with: .cancel)
    }

    /// Compares the session with the modifiers that are physically down, to recover from a
    /// release the event tap never saw.
    mutating func modifiersChanged(_ modifiers: ModifierSet) -> Output {
        guard activeToken != nil, !modifiers.isSuperset(of: configuration.holdModifiers) else { return .ignored }
        // Modifier events are never swallowed, or other apps would see a stuck key.
        return Output(command: end(with: .releaseModifiers))
    }

    private mutating func keyDown(_ keyCode: UInt16, _ modifiers: ModifierSet, _ isRepeat: Bool) -> Output {
        if isRecording {
            guard !isRepeat else { return .swallowed }
            isRecording = false
            return Output(consumesEvent: true, recorded: Shortcut(keyCode: keyCode, modifiers: modifiers))
        }
        if let token = activeToken {
            return sessionKeyDown(keyCode, modifiers, isRepeat, token)
        }
        if isRepeat {
            // Still held from the session that just ended.
            return swallowedKeys.contains(keyCode) ? .swallowed : .ignored
        }
        guard let backward = opensBackward(Shortcut(keyCode: keyCode, modifiers: modifiers)) else { return .ignored }
        lastToken += 1
        activeToken = lastToken
        return Output(consumesEvent: true, command: KeyboardCommand(token: lastToken, action: .open(backward: backward)))
    }

    /// Nil if `pressed` does not open the switcher.
    private func opensBackward(_ pressed: Shortcut) -> Bool? {
        let open = configuration.open
        if pressed == open { return false }
        // Option-Shift-Tab opens in reverse when reversing uses the opening key.
        let previous = configuration.inSession(configuration.previous)
        let reversed = Shortcut(keyCode: open.keyCode, modifiers: open.modifiers.union(previous.modifiers))
        return previous.keyCode == open.keyCode && pressed == reversed ? true : nil
    }

    private mutating func sessionKeyDown(
        _ keyCode: UInt16, _ modifiers: ModifierSet, _ isRepeat: Bool, _ token: UInt64
    ) -> Output {
        let pressed = configuration.inSession(Shortcut(keyCode: keyCode, modifiers: modifiers))
        func matches(_ action: ShortcutAction) -> Bool { configuration.inSession(configuration[action]) == pressed }
        func send(_ action: KeyboardCommand.Action) -> Output {
            Output(consumesEvent: true, command: KeyboardCommand(token: token, action: action))
        }

        if matches(.cancel) { return Output(consumesEvent: true, command: end(with: .cancel)) }
        if matches(.confirm) || (keyCode == KeyCode.keypadEnter && configuration.confirm.keyCode == KeyCode.returnKey) {
            return Output(consumesEvent: true, command: end(with: .confirm))
        }
        if matches(.previous) { return send(.previous) }
        if matches(.next) || matches(.open) { return send(.next) }

        // Q and W, with or without Command, as in the macOS app switcher. Never on repeat:
        // holding the key must not quit one app after another.
        if !isRepeat, pressed.modifiers.subtracting(.command).isEmpty {
            if keyCode == quitKey { return send(.quitApp) }
            if keyCode == closeKey { return send(.closeWindow) }
        }

        switch keyCode {
        case KeyCode.leftArrow: return send(.move(.left))
        case KeyCode.rightArrow: return send(.move(.right))
        case KeyCode.upArrow: return send(.move(.up))
        case KeyCode.downArrow: return send(.move(.down))
        default:
            // The switcher is modal. Letting this through would type into, or trigger a
            // shortcut in, the app behind it.
            return .swallowed
        }
    }

    private mutating func end(with action: KeyboardCommand.Action) -> KeyboardCommand? {
        guard let token = activeToken else { return nil }
        activeToken = nil
        return KeyboardCommand(token: token, action: action)
    }
}
