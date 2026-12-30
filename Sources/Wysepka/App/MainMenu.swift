import AppKit

/// The menu shown while the settings window is open.
@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let bar = NSMenu()
        add(to: bar, title: "Wysepka", items: [
            item(tr("Settings…", "Ustawienia…"), #selector(AppDelegate.openSettings), ","),
            .separator(),
            item(tr("Hide Wysepka", "Ukryj Wysepkę"), #selector(NSApplication.hide(_:)), "h"),
            .separator(),
            item(tr("Quit Wysepka", "Zakończ Wysepkę"), #selector(NSApplication.terminate(_:)), "q"),
        ])
        add(to: bar, title: tr("Window", "Okno"), items: [
            item(tr("Minimize", "Minimalizuj"), #selector(NSWindow.performMiniaturize(_:)), "m"),
            item(tr("Close", "Zamknij"), #selector(NSWindow.performClose(_:)), "w"),
        ])
        return bar
    }

    /// Without a target the action goes to the front window, then to the app and its delegate.
    private static func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        NSMenuItem(title: title, action: action, keyEquivalent: key)
    }

    private static func add(to bar: NSMenu, title: String, items: [NSMenuItem]) {
        let menu = NSMenu(title: title)
        for item in items { menu.addItem(item) }
        let holder = NSMenuItem()
        holder.submenu = menu
        bar.addItem(holder)
    }
}
