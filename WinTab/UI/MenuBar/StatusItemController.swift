import AppKit
import Combine
import SwiftUI

/// The menu-bar icon, its popover, and a short menu on right-click.
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let services: AppServices
    private let settings: SettingsWindowController
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var popover: NSPopover?
    private var subscriptions: Set<AnyCancellable> = []

    init(services: AppServices, settings: SettingsWindowController) {
        self.services = services
        self.settings = settings
        super.init()

        item.button?.image = Logo.menuBarImage()
        item.button?.setAccessibilityLabel(AppInfo.name)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        services.preferences.$values.map(\.showsMenuBarIcon).removeDuplicates()
            .sink { [weak self] in self?.item.isVisible = $0 }
            .store(in: &subscriptions)
        // Each publisher fires before its value is stored, so read the result on the next pass.
        Publishers.Merge3(
            services.preferences.objectWillChange, services.permissions.objectWillChange,
            services.keyboard.objectWillChange
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in self?.updateAppearance() }
        .store(in: &subscriptions)
        updateAppearance()
    }

    private var availability: SwitcherAvailability {
        SwitcherAvailability(
            preferences: services.preferences, permissions: services.permissions, keyboard: services.keyboard
        )
    }

    private func updateAppearance() {
        item.button?.appearsDisabled = availability != .on
        item.button?.toolTip = "\(AppInfo.name): \(availability.message)"
    }

    @objc private func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp { showMenu() } else { togglePopover() }
    }

    private func togglePopover() {
        if let popover, popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = item.button else { return }
        services.recheck()

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        let view = ControlCenterView(services: services) { [weak self] section in
            self?.popover?.performClose(nil)
            self?.settings.show(section)
        }
        popover.contentViewController = NSHostingController(rootView: view)
        self.popover = popover
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    /// The popover's views are only kept while it is open.
    func popoverDidClose(_ notification: Notification) {
        popover = nil
    }

    private func showMenu() {
        let menu = NSMenu()
        let toggle = menu.addItem(withTitle: "Enable Window Switching", action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.state = services.preferences.values.isEnabled ? .on : .off
        menu.addItem(.separator())
        if let release = services.updates.availableRelease {
            menu.addItem(withTitle: "Update to \(release.version)…", action: #selector(update), keyEquivalent: "")
        }
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        menu.items.forEach { $0.target = self }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit \(AppInfo.name)", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        guard let button = item.button else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 5), in: button)
    }

    @objc private func toggleEnabled() {
        services.preferences.values.isEnabled.toggle()
    }

    @objc private func update() {
        services.updates.install()
        settings.show(.general)
    }

    @objc private func openSettings() {
        settings.show()
    }
}
