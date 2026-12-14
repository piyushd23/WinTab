import SwiftUI

/// The popover under the menu-bar icon: everyday controls without opening a window.
struct ControlCenterView: View {
    @ObservedObject private var preferences: PreferencesManager
    @ObservedObject private var permissions: PermissionManager
    @ObservedObject private var loginItem: LoginItemManager
    @ObservedObject private var keyboard: KeyboardShortcutManager
    @ObservedObject private var updates: UpdateService
    private let openSettings: (SettingsSection) -> Void

    init(services: AppServices, openSettings: @escaping (SettingsSection) -> Void) {
        preferences = services.preferences
        permissions = services.permissions
        loginItem = services.loginItem
        keyboard = services.keyboard
        updates = services.updates
        self.openSettings = openSettings
    }

    private var availability: SwitcherAvailability {
        SwitcherAvailability(preferences: preferences, permissions: permissions, keyboard: keyboard)
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            if !permissions.isTrusted { permissionRequest }
            if updates.hasNews { Tile { UpdateStatusView(updates: updates) } }
            shortcuts
            appearance
            general
            footer
        }
        .padding(14)
        .frame(width: 320)
        .onAppear { permissions.beginWatching() }
        .onDisappear { permissions.endWatching() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(AppInfo.name).font(.system(size: 15, weight: .semibold))
                Text(availability.message).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Enable window switching", isOn: preferences.binding(\.isEnabled))
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(.horizontal, 4)
    }

    private var permissionRequest: some View {
        Tile {
            HStack(alignment: .top, spacing: 10) {
                SymbolBadge(symbol: "hand.raised.fill", color: .orange, size: 28)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Allow Accessibility access so WinTab can see your windows and the shortcut.")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Open System Settings") {
                            permissions.request()
                            permissions.openSystemSettings()
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Help") { openSettings(.permissions) }
                    }
                }
            }
        }
    }

    private var shortcuts: some View {
        Tile {
            VStack(spacing: 8) {
                row(ShortcutAction.open.title) { KeyCaps(shortcut: preferences.values.shortcuts.open, size: 13) }
                    .fontWeight(.medium)
                ForEach([ShortcutAction.next, .previous, .cancel]) { action in
                    row(action.title) { KeyCaps(shortcut: preferences.values.shortcuts[action], size: 11) }
                        .foregroundStyle(.secondary)
                }
                Button { openSettings(.shortcuts) } label: {
                    Text("Edit Shortcuts…").frame(maxWidth: .infinity)
                }
                .padding(.top, 2)
            }
        }
    }

    private var appearance: some View {
        Tile {
            VStack(alignment: .leading, spacing: 10) {
                LayoutChooser(selection: preferences.binding(\.style))
                if preferences.values.style == .previews, WindowPreviewService.isSupported,
                   !permissions.canRecordScreen {
                    Button { permissions.requestScreenRecording() } label: {
                        Text("Allow Window Pictures…").frame(maxWidth: .infinity)
                    }
                    .help("Optional. Needs Screen Recording permission; without it, cards show app icons.")
                }
                row("Size") {
                    OptionPicker("Size", selection: preferences.binding(\.size), title: \.title)
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                }
                row("Theme") {
                    OptionPicker("Theme", selection: preferences.binding(\.theme), title: \.title)
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                }
                row("Show on") {
                    OptionPicker("Show on", selection: preferences.binding(\.placement), title: \.title)
                        .labelsHidden()
                        .fixedSize()
                }
            }
        }
    }

    private var general: some View {
        Tile {
            VStack(alignment: .leading, spacing: 8) {
                row("Launch at login") {
                    Toggle("Launch at login", isOn: loginItem.binding)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                }
                if let error = loginItem.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.secondary)
                } else if loginItem.needsApproval {
                    Button("Allow in Login Items settings…") { loginItem.openSystemSettings() }
                }
                if permissions.isTrusted {
                    row("Accessibility access") {
                        Label("Granted", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button { openSettings(.general) } label: { Label("Settings", systemImage: "gearshape") }
                .keyboardShortcut(",")
            Button { openSettings(.about) } label: { Label("About", systemImage: "info.circle") }
            Spacer()
            Text(AppInfo.version).font(.caption).foregroundStyle(.tertiary)
            Button { NSApp.terminate(nil) } label: { Label("Quit", systemImage: "power") }
                .keyboardShortcut("q")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.top, 2)
    }

    private func row(_ title: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack {
            Text(title)
            Spacer()
            trailing()
        }
    }
}
