import AppKit
import os

/// Runs the global event tap.
///
/// The tap lives on its own thread so a busy main thread can never delay the user's typing.
/// The callback only consults `ShortcutInterpreter` and posts the outcome to the main thread.
@MainActor
final class KeyboardShortcutManager: ObservableObject {
    enum Status: Equatable {
        case stopped
        case running
        /// macOS refused to create the tap although permission appears to be granted.
        case failed
    }

    @Published private(set) var status = Status.stopped
    var onCommand: ((KeyboardCommand) -> Void)?
    /// Accessibility permission was withdrawn while the tap was running.
    var onPermissionLost: (() -> Void)?

    private var tap: EventTap?
    private var recordingHandler: ((Shortcut) -> Void)?
    private var watchdog: Timer?

    func start(configuration: ShortcutConfiguration) {
        if let tap {
            tap.ensureEnabled()
            return
        }
        guard AXIsProcessTrusted() else { return }

        let tap = EventTap(configuration: configuration) { [weak self] output in
            DispatchQueue.main.async { self?.deliver(output) }
        } onDisabled: { [weak self] in
            DispatchQueue.main.async { self?.recheck() }
        }
        if tap.start() {
            self.tap = tap
            status = .running
            refreshKeyboardLayout()
        } else {
            status = .failed
        }
    }

    func stop() {
        abortSession()
        recordingHandler = nil
        tap?.stop()
        tap = nil
        status = .stopped
    }

    /// Takes effect with the next key press. Any open session is cancelled, since the keys that
    /// would end it may have changed.
    func update(_ configuration: ShortcutConfiguration) {
        guard let tap, tap.configuration != configuration else { return }
        abortSession()
        tap.interpreter.withLock { $0.configuration = configuration }
    }

    /// Finds the keys labelled Q and W, which sit elsewhere on layouts such as AZERTY.
    func refreshKeyboardLayout() {
        let quit = Shortcut.keyCode(producing: "q") ?? 12
        let close = Shortcut.keyCode(producing: "w") ?? 13
        tap?.interpreter.withLock {
            $0.quitKey = quit
            $0.closeKey = close
        }
    }

    /// Cancels any session; used when the modifier state can no longer be trusted.
    func abortSession() {
        guard let command = tap?.interpreter.withLock({ $0.abort() }) else { return }
        deliver(ShortcutInterpreter.Output(command: command))
    }

    func sessionEnded(_ token: UInt64) {
        tap?.interpreter.withLock { $0.endSession(token) }
        watchdog?.invalidate()
        watchdog = nil
    }

    func recheck() {
        guard let tap else { return }
        guard AXIsProcessTrusted() else {
            stop()
            onPermissionLost?()
            return
        }
        tap.ensureEnabled()
        tap.reconcileModifiers()
    }

    // MARK: Recording

    /// Captures the next key press, including combinations macOS would otherwise act on.
    /// Returns false when the tap is not running.
    func beginRecording(_ handler: @escaping (Shortcut) -> Void) -> Bool {
        guard let tap, status == .running else { return false }
        abortSession()
        recordingHandler = handler
        tap.interpreter.withLock { $0.isRecording = true }
        return true
    }

    func endRecording() {
        recordingHandler = nil
        tap?.interpreter.withLock { $0.isRecording = false }
    }

    // MARK: Delivery

    private func deliver(_ output: ShortcutInterpreter.Output) {
        if let shortcut = output.recorded {
            let handler = recordingHandler
            recordingHandler = nil
            handler?(shortcut)
        }
        if let command = output.command {
            if case .open = command.action { startWatchdog() }
            onCommand?(command)
        }
    }

    /// Password fields and other secure input hide key events from the tap, so the release of the
    /// modifier can go missing. Only while the switcher is open, compare with the real state.
    private func startWatchdog() {
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.recheck() }
        }
    }
}

/// The Quartz event tap and the thread it runs on.
private final class EventTap: @unchecked Sendable {
    let interpreter: OSAllocatedUnfairLock<ShortcutInterpreter>
    private let output: @Sendable (ShortcutInterpreter.Output) -> Void
    private let onDisabled: @Sendable () -> Void
    private var port: CFMachPort?
    private var runLoop: CFRunLoop?

    var configuration: ShortcutConfiguration { interpreter.withLock { $0.configuration } }

    init(
        configuration: ShortcutConfiguration,
        output: @escaping @Sendable (ShortcutInterpreter.Output) -> Void,
        onDisabled: @escaping @Sendable () -> Void
    ) {
        interpreter = OSAllocatedUnfairLock(initialState: ShortcutInterpreter(configuration: configuration))
        self.output = output
        self.onDisabled = onDisabled
    }

    func start() -> Bool {
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let tap = Unmanaged<EventTap>.fromOpaque(context).takeUnretainedValue()
            return tap.handle(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        self.port = port

        let ready = DispatchSemaphore(value: 0)
        // The thread keeps `self` alive, which the unretained callback context relies on.
        let thread = Thread { [self] in
            runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(runLoop, CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
            ready.signal()
            CFRunLoopRun()
            withExtendedLifetime(self) {}
        }
        thread.name = "WinTab.event-tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return true
    }

    func stop() {
        guard let port, let runLoop else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        CFMachPortInvalidate(port)
        CFRunLoopStop(runLoop)
        self.port = nil
        self.runLoop = nil
    }

    func ensureEnabled() {
        guard let port, !CGEvent.tapIsEnabled(tap: port) else { return }
        CGEvent.tapEnable(tap: port, enable: true)
    }

    func reconcileModifiers() {
        let modifiers = ModifierSet(CGEventSource.flagsState(.combinedSessionState))
        let result = interpreter.withLock { $0.modifiersChanged(modifiers) }
        if result != .ignored { output(result) }
    }

    /// Returns whether to swallow the event. Runs on the tap thread for every key press.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let input: ShortcutInterpreter.Event
        switch type {
        case .keyDown:
            input = .keyDown(
                keyCode: UInt16(event.getIntegerValueField(.keyboardEventKeycode)),
                modifiers: ModifierSet(event.flags),
                isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            )
        case .keyUp:
            input = .keyUp(keyCode: UInt16(event.getIntegerValueField(.keyboardEventKeycode)))
        case .flagsChanged:
            input = .modifiersChanged(ModifierSet(event.flags))
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // Never re-enable blindly: after permission is revoked, that would freeze the
            // keyboard. `recheck` looks at the permission first.
            onDisabled()
            return false
        default:
            return false
        }
        let result = interpreter.withLock { $0.handle(input) }
        if result.command != nil || result.recorded != nil { output(result) }
        return result.consumesEvent
    }
}

extension ModifierSet {
    init(_ flags: CGEventFlags) {
        self = []
        if flags.contains(.maskControl) { insert(.control) }
        if flags.contains(.maskAlternate) { insert(.option) }
        if flags.contains(.maskShift) { insert(.shift) }
        if flags.contains(.maskCommand) { insert(.command) }
    }

    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.command) { insert(.command) }
    }
}
