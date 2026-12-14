import AppKit
import SwiftUI

/// Records, validates and saves shortcuts. At most one field records at a time.
@MainActor
final class ShortcutRecorder: ObservableObject {
    struct Feedback: Equatable {
        let action: ShortcutAction
        let shortcut: Shortcut
        let issue: ShortcutIssue
    }

    @Published private(set) var recording: ShortcutAction?
    @Published private(set) var feedback: Feedback?

    private let preferences: PreferencesManager
    private let keyboard: KeyboardShortcutManager
    private var monitor: Any?
    private var timeout: DispatchWorkItem?

    init(preferences: PreferencesManager, keyboard: KeyboardShortcutManager) {
        self.preferences = preferences
        self.keyboard = keyboard
    }

    func toggle(_ action: ShortcutAction) {
        let wasRecording = recording == action
        cancel()
        if !wasRecording { begin(action) }
    }

    func cancel() {
        stop()
        feedback = nil
    }

    /// Accepts a combination in spite of a warning. Blocking problems cannot be overridden.
    func confirmFeedback() {
        guard let feedback, !feedback.issue.isBlocking else { return }
        preferences.values.shortcuts[feedback.action] = feedback.shortcut
        self.feedback = nil
    }

    func restoreDefaults() {
        cancel()
        preferences.values.shortcuts = .default
    }

    private func begin(_ action: ShortcutAction) {
        recording = action
        // The event tap also sees combinations that macOS would otherwise act on, such as
        // Command-Tab. Without permission, fall back to the keys this window receives.
        if !keyboard.beginRecording({ [weak self] in self?.captured($0) }) {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let shortcut = Shortcut(keyCode: event.keyCode, modifiers: ModifierSet(event.modifierFlags))
                MainActor.assumeIsolated { self?.captured(shortcut) }
                return nil
            }
        }
        // Recording swallows a key press, so never leave it on unattended.
        let timeout = DispatchWorkItem { [weak self] in self?.stop() }
        self.timeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: timeout)
    }

    private func captured(_ shortcut: Shortcut) {
        guard let action = recording else { return }
        stop()
        if shortcut == Shortcut(keyCode: KeyCode.escape), action != .cancel { return }

        let issues = preferences.values.shortcuts.issues(
            assigning: shortcut, to: action, systemOwner: SystemShortcuts.owner(of:)
        )
        if let issue = issues.first {
            feedback = Feedback(action: action, shortcut: shortcut, issue: issue)
        } else {
            preferences.values.shortcuts[action] = shortcut
        }
    }

    private func stop() {
        recording = nil
        timeout?.cancel()
        timeout = nil
        keyboard.endRecording()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

/// A button that shows a shortcut and records a new one when pressed.
struct ShortcutField: View {
    let action: ShortcutAction
    @ObservedObject var recorder: ShortcutRecorder
    @ObservedObject var preferences: PreferencesManager

    private var isRecording: Bool { recorder.recording == action }

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Button { recorder.toggle(action) } label: {
                Group {
                    if isRecording {
                        Text("Press shortcut…").foregroundStyle(Color.accentColor).frame(height: 23)
                    } else {
                        KeyCaps(shortcut: preferences.values.shortcuts[action])
                    }
                }
                .padding(4)
                .frame(minWidth: 130, alignment: isRecording ? .center : .trailing)
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(isRecording ? Color.accentColor : .clear, lineWidth: 2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(action.title) shortcut")
            .accessibilityValue(isRecording ? "Recording" : preferences.values.shortcuts[action].displayString)
            .help(isRecording ? "Press Esc to stop" : "Click, then press the new shortcut")

            if let feedback = recorder.feedback, feedback.action == action {
                HStack(spacing: 8) {
                    Text("\(feedback.shortcut.displayString): \(feedback.issue.message)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !feedback.issue.isBlocking {
                        Button("Use Anyway") { recorder.confirmFeedback() }
                        Button("Keep Current") { recorder.cancel() }
                    }
                }
                .controlSize(.small)
            }
        }
    }
}
