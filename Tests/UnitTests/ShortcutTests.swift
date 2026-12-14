import Foundation
import Testing
@testable import WinTab

@Suite struct ShortcutTests {
    @Test(arguments: [
        ("option+tab", KeyCode.tab, ModifierSet.option),
        ("Alt + Tab", KeyCode.tab, .option),
        ("cmd+shift+k", 40, [.command, .shift]),
        ("ctrl+key:110", 110, .control),
        ("escape", KeyCode.escape, []),
        ("esc", KeyCode.escape, []),
        ("control+`", 50, .control),
    ] as [(String, UInt16, ModifierSet)])
    func parses(_ text: String, _ keyCode: UInt16, _ modifiers: ModifierSet) {
        #expect(Shortcut(string: text) == Shortcut(keyCode: keyCode, modifiers: modifiers))
    }

    @Test(arguments: ["", "option", "option+", "hyper+tab", "option+nokey", "key:99999", "tab+option"])
    func rejects(_ text: String) {
        #expect(Shortcut(string: text) == nil)
    }

    @Test func everyKeyCodeRoundTrips() {
        for code in UInt16(0)...200 {
            let shortcut = Shortcut(keyCode: code, modifiers: [.option, .command])
            #expect(Shortcut(string: shortcut.stringValue) == shortcut)
        }
    }

    @Test func displaysSymbolsInSystemOrder() {
        #expect(([.command, .shift, .option, .control] as ModifierSet).symbols == "⌃⌥⇧⌘")
    }
}

@Suite struct ShortcutConfigurationTests {
    let defaults = ShortcutConfiguration.default

    @Test func defaultsAreValid() { #expect(defaults.isValid) }

    @Test(arguments: [ModifierSet(), .shift])
    func openingNeedsAModifierToHold(_ modifiers: ModifierSet) {
        let issues = defaults.issues(assigning: Shortcut(keyCode: 50, modifiers: modifiers), to: .open)
        #expect(issues.first == .needsModifier)
    }

    @Test func detectsDuplicates() {
        #expect(defaults.issues(assigning: defaults.cancel, to: .confirm) == [.duplicate(.cancel)])
        #expect(defaults.issues(assigning: defaults.next, to: .previous).contains(.duplicate(.next)))
    }

    @Test func heldModifiersDoNotHideADuplicate() {
        // Pressed while Option is down, Option-Escape and Escape are the same thing.
        let shortcut = Shortcut(keyCode: KeyCode.escape, modifiers: .option)
        #expect(defaults.issues(assigning: shortcut, to: .next) == [.duplicate(.cancel)])
    }

    @Test func openAndNextMayShareAKey() {
        #expect(defaults.issues(assigning: defaults.open, to: .open).isEmpty)
        #expect(defaults.issues(assigning: Shortcut(keyCode: KeyCode.tab), to: .next).isEmpty)
    }

    @Test func changingOpenIsCheckedAgainstTheOthers() {
        let issues = defaults.issues(assigning: Shortcut(keyCode: KeyCode.escape, modifiers: .command), to: .open)
        #expect(issues == [.duplicate(.cancel)])
    }

    @Test func arrowKeysAreReserved() {
        #expect(defaults.issues(assigning: Shortcut(keyCode: KeyCode.leftArrow), to: .next) == [.reservedForNavigation])
    }

    @Test func systemConflictsWarnButDoNotBlock() {
        let shortcut = Shortcut(keyCode: KeyCode.tab, modifiers: .command)
        let issues = defaults.issues(assigning: shortcut, to: .open) { _ in "macOS" }
        #expect(issues == [.systemConflict("macOS")])
        #expect(!issues[0].isBlocking)
    }

    @MainActor
    @Test func commandTabIsKnownToBelongToMacOS() {
        #expect(SystemShortcuts.owner(of: Shortcut(keyCode: KeyCode.tab, modifiers: .command)) != nil)
        #expect(SystemShortcuts.owner(of: ShortcutConfiguration.default.open) == nil)
    }
}

@Suite struct ShortcutInterpreterTests {
    var interpreter = ShortcutInterpreter()

    private mutating func press(
        _ keyCode: UInt16, _ modifiers: ModifierSet = .option, isRepeat: Bool = false
    ) -> ShortcutInterpreter.Output {
        interpreter.handle(.keyDown(keyCode: keyCode, modifiers: modifiers, isRepeat: isRepeat))
    }

    @Test mutating func unrelatedTypingPassesThrough() {
        let events: [(UInt16, ModifierSet)] = [
            (0, []), (KeyCode.tab, []), (KeyCode.tab, .command), (KeyCode.tab, [.option, .command]),
            (KeyCode.escape, .option),
        ]
        for (code, modifiers) in events {
            #expect(press(code, modifiers) == .ignored)
            #expect(interpreter.handle(.keyUp(keyCode: code)) == .ignored)
        }
        #expect(interpreter.handle(.modifiersChanged(.option)) == .ignored)
        #expect(interpreter.handle(.modifiersChanged([])) == .ignored)
    }

    @Test mutating func fullSession() {
        let open = press(KeyCode.tab)
        #expect(open.consumesEvent)
        #expect(open.command == KeyboardCommand(token: 1, action: .open(backward: false)))
        #expect(press(KeyCode.tab).command?.action == .next)
        #expect(press(KeyCode.tab, [.option, .shift]).command?.action == .previous)
        #expect(press(KeyCode.downArrow).command?.action == .move(.down))

        let release = interpreter.handle(.modifiersChanged([]))
        #expect(release.command == KeyboardCommand(token: 1, action: .releaseModifiers))
        #expect(!release.consumesEvent, "other apps must see the modifier go up")
        #expect(interpreter.activeToken == nil)
    }

    @Test mutating func releasingShiftKeepsTheSessionOpen() {
        _ = press(KeyCode.tab)
        #expect(interpreter.handle(.modifiersChanged([.option, .shift])) == .ignored)
        #expect(interpreter.handle(.modifiersChanged(.option)) == .ignored)
        #expect(interpreter.activeToken == 1)
    }

    @Test mutating func shiftOpensBackward() {
        #expect(press(KeyCode.tab, [.option, .shift]).command?.action == .open(backward: true))
    }

    @Test mutating func cancelEndsTheSessionOnce() {
        _ = press(KeyCode.tab)
        #expect(press(KeyCode.escape).command?.action == .cancel)
        #expect(interpreter.handle(.modifiersChanged([])) == .ignored)
    }

    @Test(arguments: [KeyCode.returnKey, KeyCode.keypadEnter])
    func confirm(_ key: UInt16) {
        var copy = self
        _ = copy.press(KeyCode.tab)
        #expect(copy.press(key).command?.action == .confirm)
    }

    @Test mutating func keysAreSwallowedInPairs() {
        _ = press(KeyCode.tab)
        _ = press(KeyCode.escape)
        // Still holding both keys after the session: neither may leak into the front app.
        #expect(press(KeyCode.escape, isRepeat: true) == .swallowed)
        #expect(interpreter.handle(.keyUp(keyCode: KeyCode.escape)) == .swallowed)
        #expect(interpreter.handle(.keyUp(keyCode: KeyCode.tab)) == .swallowed)
        #expect(interpreter.handle(.keyUp(keyCode: KeyCode.tab)) == .ignored)
    }

    @Test mutating func otherKeysDoNotReachTheAppBehind() {
        _ = press(KeyCode.tab)
        #expect(press(0) == .swallowed)
    }

    @Test(arguments: [ModifierSet.option, [.option, .command]])
    func quitAndCloseKeys(_ modifiers: ModifierSet) {
        var copy = self
        #expect(copy.press(12, modifiers) == .ignored, "only while the switcher is open")
        _ = copy.press(KeyCode.tab)
        #expect(copy.press(12, modifiers).command?.action == .quitApp)
        #expect(copy.press(12, modifiers, isRepeat: true) == .swallowed, "holding Q quits one app only")
        #expect(copy.press(13, modifiers).command?.action == .closeWindow)
        #expect(copy.press(12, modifiers.union(.shift)) == .swallowed)
    }

    @Test mutating func quitWorksWithCommandTab() {
        interpreter.configuration.open = Shortcut(keyCode: KeyCode.tab, modifiers: .command)
        #expect(press(12, .command) == .ignored, "Command-Q must keep working everywhere else")
        _ = press(KeyCode.tab, .command)
        #expect(press(12, .command).command?.action == .quitApp)
    }

    @Test mutating func endingAnOldSessionKeepsTheNewOne() {
        _ = press(KeyCode.tab)
        _ = interpreter.handle(.modifiersChanged([]))
        _ = press(KeyCode.tab)
        interpreter.endSession(1)
        #expect(interpreter.activeToken == 2)
        interpreter.endSession(2)
        #expect(interpreter.activeToken == nil)
    }

    @Test mutating func recordingCapturesOneShortcutAndNothingOpens() {
        interpreter.isRecording = true
        let output = press(KeyCode.tab, .command)
        #expect(output.recorded == Shortcut(keyCode: KeyCode.tab, modifiers: .command))
        #expect(output.consumesEvent && output.command == nil)
        #expect(press(KeyCode.tab, .command) == .ignored)
    }

    @Test mutating func customShortcuts() {
        interpreter.configuration.open = Shortcut(keyCode: 50, modifiers: .control)
        interpreter.configuration.next = Shortcut(keyCode: 38)
        interpreter.configuration.previous = Shortcut(keyCode: 40)
        #expect(press(KeyCode.tab) == .ignored)
        #expect(press(50, .control).command?.action == .open(backward: false))
        #expect(press(38, .control).command?.action == .next)
        #expect(press(50, .control).command?.action == .next)
        #expect(press(40, .control).command?.action == .previous)
        #expect(interpreter.handle(.modifiersChanged([])).command?.action == .releaseModifiers)
    }

    @Test mutating func abortReportsCancellation() {
        #expect(interpreter.abort() == nil)
        _ = press(KeyCode.tab)
        #expect(interpreter.abort()?.action == .cancel)
        #expect(interpreter.activeToken == nil)
    }
}
