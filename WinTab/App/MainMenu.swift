import AppKit

/// Never visible in the menu bar of an agent app, but it provides the standard key
/// equivalents (close, quit, edit commands) in the settings window.
enum MainMenu {
    @MainActor
    static func make() -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let submenu = NSMenu(title: title)
            for (title, action, key) in items { submenu.addItem(withTitle: title, action: action, keyEquivalent: key) }
            let item = NSMenuItem()
            item.submenu = submenu
            menu.addItem(item)
        }
        add("WinTab", [("Quit WinTab", #selector(NSApplication.terminate), "q")])
        add("Edit", [
            ("Undo", Selector(("undo:")), "z"), ("Redo", Selector(("redo:")), "Z"),
            ("Cut", #selector(NSText.cut), "x"), ("Copy", #selector(NSText.copy), "c"),
            ("Paste", #selector(NSText.paste), "v"), ("Select All", #selector(NSText.selectAll), "a"),
        ])
        add("Window", [
            ("Close", #selector(NSWindow.performClose), "w"), ("Minimize", #selector(NSWindow.performMiniaturize), "m"),
        ])
        return menu
    }
}
