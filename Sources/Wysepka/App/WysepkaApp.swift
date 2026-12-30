import AppKit
import Combine
import SwiftUI

@main
enum WysepkaApp {
    @MainActor private static let delegate = AppDelegate()

    @MainActor
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--snapshots"), flag + 1 < arguments.count {
            Snapshots.write(to: URL(fileURLWithPath: arguments[flag + 1]))
            return
        }
        if let flag = arguments.firstIndex(of: "--listen"), flag + 1 < arguments.count {
            app.setActivationPolicy(.accessory)
            ListeningCheck.run(writingTo: URL(fileURLWithPath: arguments[flag + 1]))
            return
        }
        app.delegate = delegate
        app.mainMenu = MainMenu.make()
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let coordinator = Coordinator()
    private lazy var settings = SettingsWindow(
        preferences: coordinator.preferences, equalizer: coordinator.model.equalizer)
    private var statusItem: NSStatusItem?
    private var observer: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator.onPermissionGranted = { [weak self] in
            Relaunch.now(showingSettings: self?.settings.isVisible == true)
        }
        coordinator.start(openSettings: { [weak self] in self?.settings.show() })
        updateStatusItem()
        observer = coordinator.preferences.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.updateStatusItem() } }

        // The island is easy to miss, so the first launch has to show that something happened.
        let launchedBefore = "launchedBefore"
        if !UserDefaults.standard.bool(forKey: launchedBefore) {
            UserDefaults.standard.set(true, forKey: launchedBefore)
            settings.show()
        } else if CommandLine.arguments.contains(Relaunch.showSettings) {
            settings.show()
        }
    }

    /// Opening the app again is the way back to the settings when the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settings.show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { coordinator.stop() }

    private func updateStatusItem() {
        guard coordinator.preferences.showMenuBarIcon else {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "water.waves", accessibilityDescription: "Wysepka")
        let menu = NSMenu()
        menu.addItem(
            withTitle: tr("Settings…", "Ustawienia…"), action: #selector(openSettings), keyEquivalent: ",")
            .target = self
        menu.addItem(.separator())
        menu.addItem(
            withTitle: tr("Quit Wysepka", "Zakończ Wysepkę"),
            action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    @objc func openSettings() { settings.show() }
}
