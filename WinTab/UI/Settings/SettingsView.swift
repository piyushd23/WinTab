import SwiftUI

struct SettingsView: View {
    let services: AppServices
    @ObservedObject var navigation: SettingsNavigation

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $navigation.section) { section in
                Label {
                    Text(section.title)
                } icon: {
                    SymbolBadge(symbol: section.symbol, color: section.color)
                }
                .padding(.vertical, 3)
                .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 205, ideal: 215, max: 250)
        } detail: {
            detail(navigation.section ?? .general)
                .formStyle(.grouped)
                .navigationTitle((navigation.section ?? .general).title)
        }
    }

    @ViewBuilder
    private func detail(_ section: SettingsSection) -> some View {
        switch section {
        case .general: GeneralSettings(preferences: services.preferences, loginItem: services.loginItem, updates: services.updates)
        case .shortcuts: ShortcutSettings(preferences: services.preferences, recorder: services.recorder)
        case .appearance: AppearanceSettings(preferences: services.preferences)
        case .windows: WindowBehaviorSettings(preferences: services.preferences)
        case .exclusions: ExclusionSettings(preferences: services.preferences)
        case .permissions: PermissionSettings(permissions: services.permissions, keyboard: services.keyboard)
        case .about: AboutSettings()
        }
    }
}

private struct GeneralSettings: View {
    @ObservedObject var preferences: PreferencesManager
    @ObservedObject var loginItem: LoginItemManager
    let updates: UpdateService
    @State private var confirmsRestore = false

    var body: some View {
        Form {
            Section {
                Toggle("Enable window switching", isOn: preferences.binding(\.isEnabled))
            }
            Section {
                Toggle("Launch at login", isOn: loginItem.binding)
                if let error = loginItem.errorMessage {
                    Text(error).foregroundStyle(.secondary)
                } else if loginItem.needsApproval {
                    LabeledContent("Login item is turned off in System Settings") {
                        Button("Open Login Items…") { loginItem.openSystemSettings() }
                    }
                }
                Toggle("Start quietly in the menu bar", isOn: preferences.binding(\.startsInMenuBar))
                Toggle(isOn: preferences.binding(\.showsMenuBarIcon)) {
                    Text("Show menu bar icon")
                    Text("When hidden, open WinTab again from Finder or Spotlight to get back here.")
                }
            }
            Section {
                UpdateStatusView(updates: updates)
                Toggle("Check for updates automatically", isOn: preferences.binding(\.checksForUpdates))
            } footer: {
                Text("Asks GitHub for the latest version at most once a day. Nothing about you or your windows is sent.")
            }
            Section {
                LabeledContent("Settings and shortcuts") {
                    Button("Restore Defaults…") { confirmsRestore = true }
                }
            }
        }
        .onAppear { loginItem.refresh() }
        .confirmationDialog("Restore all settings to their defaults?", isPresented: $confirmsRestore) {
            Button("Restore Defaults", role: .destructive) { preferences.restoreDefaults() }
        } message: {
            Text("This also resets your shortcuts and the list of excluded apps.")
        }
    }
}

private struct ShortcutSettings: View {
    @ObservedObject var preferences: PreferencesManager
    @ObservedObject var recorder: ShortcutRecorder

    var body: some View {
        Form {
            Section {
                field(.open)
            } footer: {
                Text("Hold the modifier to keep the switcher open. Release it to switch.")
            }
            Section("While the switcher is open") {
                ForEach([ShortcutAction.next, .previous, .confirm, .cancel]) { field($0) }
                LabeledContent("Move selection", value: "← → ↑ ↓")
                LabeledContent("Quit the selected app", value: "Q")
                LabeledContent("Close the selected window", value: "W")
            }
            Section {
                LabeledContent("All shortcuts") {
                    Button("Restore Defaults") { recorder.restoreDefaults() }
                        .disabled(preferences.values.shortcuts == .default)
                }
            }
        }
        .onDisappear { recorder.cancel() }
    }

    private func field(_ action: ShortcutAction) -> some View {
        HStack {
            Text(action.title)
            Spacer()
            ShortcutField(action: action, recorder: recorder, preferences: preferences)
        }
    }
}

private struct AppearanceSettings: View {
    @ObservedObject var preferences: PreferencesManager

    var body: some View {
        Form {
            Section {
                OptionPicker("Theme", selection: preferences.binding(\.theme), title: \.title)
                    .pickerStyle(.segmented)
            }
            Section("Switcher") {
                LayoutChooser(selection: preferences.binding(\.style), height: 76).padding(.vertical, 4)
                OptionPicker("Size", selection: preferences.binding(\.size), title: \.title)
                    .pickerStyle(.segmented)
                OptionPicker("Density", selection: preferences.binding(\.density), title: \.title)
                    .pickerStyle(.segmented)
                OptionPicker("Show on", selection: preferences.binding(\.placement), title: \.title)
            }
        }
    }
}

private struct WindowBehaviorSettings: View {
    @ObservedObject var preferences: PreferencesManager

    var body: some View {
        Form {
            Section("Include") {
                Toggle("Minimized windows", isOn: preferences.binding(\.includesMinimized))
                Toggle("Windows of hidden apps", isOn: preferences.binding(\.includesHidden))
            }
            Section("Show") {
                // At least one label stays on, or windows of the same app would look identical.
                Toggle("Window titles", isOn: preferences.binding(\.showsWindowTitles))
                    .disabled(!preferences.values.showsAppNames)
                Toggle("App names", isOn: preferences.binding(\.showsAppNames))
                    .disabled(!preferences.values.showsWindowTitles)
            }
            Section("Switching") {
                OptionPicker("Order", selection: preferences.binding(\.sortOrder), title: \.title)
                OptionPicker("Bring forward", selection: preferences.binding(\.activation), title: \.title)
            }
            Section("Limits set by macOS") {
                Text("A window on another Space appears once WinTab has seen it, so visit each Space once after starting.")
                Text("Tabs in Finder, Terminal and similar apps count as one window: the one showing.")
                Text("Some games and cross-platform apps do not describe their windows to macOS and may be missing.")
            }
            .foregroundStyle(.secondary)
        }
    }
}

private struct ExclusionSettings: View {
    private struct Item: Identifiable {
        let id: String
        let name: String
        let isRunning: Bool
    }

    @ObservedObject var preferences: PreferencesManager
    @State private var items: [Item] = []
    @State private var search = ""

    private var visibleItems: [Item] {
        search.isEmpty ? items : items.filter {
            $0.name.localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        Form {
            Section {
                TextField("Search", text: $search, prompt: Text("App name"))
                if visibleItems.isEmpty { Text("No matching apps").foregroundStyle(.secondary) }
                ForEach(visibleItems) { item in
                    Toggle(isOn: isExcluded(item.id)) {
                        HStack(spacing: 8) {
                            Image(nsImage: IconCache.shared.icon(bundleID: item.id))
                                .resizable()
                                .frame(width: 22, height: 22)
                            Text(item.name)
                            if !item.isRunning { Text("Not running").foregroundStyle(.secondary) }
                        }
                    }
                    .toggleStyle(.checkbox)
                }
            } header: {
                Text("Hide windows of these apps")
            } footer: {
                HStack {
                    Text("Lists running apps and apps you have excluded.")
                    Spacer()
                    Button("Include All") { preferences.values.excludedBundleIDs = [] }
                        .disabled(preferences.values.excludedBundleIDs.isEmpty)
                }
            }
        }
        .onAppear(perform: load)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in
            load()
        }
    }

    private func isExcluded(_ id: String) -> Binding<Bool> {
        Binding {
            preferences.values.excludedBundleIDs.contains(id)
        } set: { isExcluded in
            if isExcluded {
                preferences.values.excludedBundleIDs.insert(id)
            } else {
                preferences.values.excludedBundleIDs.remove(id)
            }
        }
    }

    private func load() {
        var names: [String: String] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            if let id = app.bundleIdentifier { names[id] = app.localizedName ?? id }
        }
        let running = Set(names.keys)
        for id in preferences.values.excludedBundleIDs where names[id] == nil {
            names[id] = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
                .map { FileManager.default.displayName(atPath: $0.path) } ?? id
        }
        items = names.map { Item(id: $0.key, name: $0.value, isRunning: running.contains($0.key)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

private struct PermissionSettings: View {
    @ObservedObject var permissions: PermissionManager
    @ObservedObject var keyboard: KeyboardShortcutManager

    var body: some View {
        Form {
            Section {
                LabeledContent("Accessibility") {
                    Label(
                        permissions.isTrusted ? "Granted" : "Not granted",
                        systemImage: permissions.isTrusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(permissions.isTrusted ? Color.green : .orange)
                }
                if keyboard.status == .failed {
                    Text("macOS refused keyboard monitoring. Quit and reopen WinTab; if that does not help, remove it from the Accessibility list and add it again.")
                }
            } footer: {
                Text("Used to list your windows, bring the chosen one forward, and notice the shortcut. Your window titles and keys never leave this Mac, and WinTab keeps no record of them.")
            }
            if !permissions.isTrusted {
                Section("How to grant access") {
                    Text("1. Open Accessibility in System Settings.")
                    Text("2. Turn on WinTab.")
                    Text("Already on? It belongs to an earlier version. Select WinTab, remove it with the − button, then add it again with +.")
                        .foregroundStyle(.secondary)
                    Text("3. Return here. Switching starts by itself.")
                    Button("Open System Settings") {
                        permissions.request()
                        permissions.openSystemSettings()
                    }
                }
            }
            Section {
                LabeledContent("Screen Recording") {
                    if !WindowPreviewService.isSupported {
                        Text("Needs macOS 14").foregroundStyle(.secondary)
                    } else if permissions.canRecordScreen {
                        Text("Granted").foregroundStyle(.secondary)
                    } else {
                        Button("Allow Window Previews…") { permissions.requestScreenRecording() }
                    }
                }
            } footer: {
                Text("Optional. Shows a picture of each window in the switcher instead of its app icon. Pictures are taken only while the switcher is open and are never saved. macOS may ask you to reopen WinTab.")
            }
        }
        .onAppear { permissions.beginWatching() }
        .onDisappear { permissions.endWatching() }
    }
}

private struct AboutSettings: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 128, height: 128)
            Text(AppInfo.name).font(.system(size: 28, weight: .bold))
            Text("Version \(AppInfo.version)").foregroundStyle(.secondary)
            Text("Switch windows. Stay in flow.")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
