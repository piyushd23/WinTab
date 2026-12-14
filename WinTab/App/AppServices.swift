import AppKit
import Combine

/// Builds and connects the app's objects. The only place that knows about all of them.
@MainActor
final class AppServices {
    let preferences: PreferencesManager
    let permissions = PermissionManager()
    let loginItem = LoginItemManager()
    let keyboard = KeyboardShortcutManager()
    let discovery: WindowDiscoveryService
    let engine: SwitcherEngine
    let recorder: ShortcutRecorder
    let previews = WindowPreviewService()
    let updates: UpdateService
    private let panel: SwitcherPanelController
    private var subscriptions: Set<AnyCancellable> = []

    init(preferences: PreferencesManager) {
        self.preferences = preferences
        updates = UpdateService(preferences: preferences)
        let values = { [unowned preferences] in preferences.values }
        discovery = WindowDiscoveryService(tracker: WindowActivityTracker(), preferences: values)
        let activator = WindowActivationService(discovery: discovery, preferences: values)
        engine = SwitcherEngine(windows: discovery, activator: activator)
        panel = SwitcherPanelController(engine: engine, previews: previews, preferences: values)
        recorder = ShortcutRecorder(preferences: preferences, keyboard: keyboard)
    }

    func start() {
        keyboard.onCommand = { [weak engine] in engine?.handle($0) }
        keyboard.onPermissionLost = { [weak permissions] in permissions?.refresh() }
        engine.onSessionEnded = { [weak keyboard] in keyboard?.sessionEnded($0) }
        // No other window is brought forward instead, so let the user know nothing happened.
        engine.onActivationFailed = { result in if result != .unconfirmed { NSSound.beep() } }
        engine.onCloseFailed = { NSSound.beep() }
        discovery.onChange = { [weak engine] in engine?.windowsDidChange() }

        updates.checkIfDue()

        // Run only while switching is both wanted and possible.
        preferences.$values.map(\.isEnabled).removeDuplicates()
            .combineLatest(permissions.$isTrusted.removeDuplicates())
            .sink { [weak self] isEnabled, isTrusted in self?.setRunning(isEnabled && isTrusted) }
            .store(in: &subscriptions)
        preferences.$values.map(\.shortcuts).removeDuplicates()
            .sink { [weak keyboard] in keyboard?.update($0) }
            .store(in: &subscriptions)
    }

    func stop() {
        setRunning(false)
    }

    /// Cheap check of everything macOS can change behind the app's back.
    func recheck() {
        permissions.refresh()
        loginItem.refresh()
        keyboard.recheck()
        keyboard.refreshKeyboardLayout()
        updates.checkIfDue()
        if preferences.values.isEnabled, permissions.isTrusted { setRunning(true) }
    }

    private func setRunning(_ isRunning: Bool) {
        if isRunning {
            discovery.start()
            keyboard.start(configuration: preferences.values.shortcuts)
        } else {
            keyboard.stop()
            discovery.stop()
            previews.discardAll()
        }
    }
}
