import AppKit
import Combine
import ServiceManagement
import SwiftUI

/// While this window is open, Wysepka is an ordinary app in the Dock and in Command-Tab.
/// Closing it leaves only the island and the menu bar icon.
@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let preferences: Preferences
    private let equalizer: Equalizer
    private var window: NSWindow?

    var isVisible: Bool { window?.isVisible == true }

    init(preferences: Preferences, equalizer: Equalizer) {
        self.preferences = preferences
        self.equalizer = equalizer
        super.init()
    }

    func show() {
        let window = self.window ?? make()
        self.window = window
        NSApplication.shared.setActivationPolicy(.regular)
        // The new policy has to settle first, or the menu bar stays that of the previous app.
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                NSApplication.shared.activate(ignoringOtherApps: true)
                if window.isMiniaturized { window.deminiaturize(nil) }
                window.makeKeyAndOrderFront(nil)
            }
        }
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                // It may have been opened again in the meantime.
                guard self?.window?.isVisible != true else { return }
                NSApplication.shared.setActivationPolicy(.accessory)
            }
        }
    }

    private func make() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 640),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = tr("Wysepka Settings", "Ustawienia Wysepki")
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(
            rootView: SettingsView(preferences: preferences, equalizer: equalizer))
        window.center()
        return window
    }
}

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    /// Not observed: it changes thirty times a second.
    let equalizer: Equalizer

    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var hasPermission = MediaKeyTap.isPermitted
    @State private var equalizerHearsNothing = false
    private let permissionCheck = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section(tr("What to show", "Co pokazywać")) {
                Toggle(tr("Music and other media", "Muzyka i inne multimedia"), isOn: $preferences.showNowPlaying)
                if Equalizer.isSupported {
                    Toggle(isOn: $preferences.realEqualizer) {
                        Text(tr("Equalizer follows the sound", "Equalizer reaguje na dźwięk"))
                        Text(tr(
                            "The sound is only analysed on the spot, never recorded. Off: a drawn wave.",
                            "Dźwięk jest tylko analizowany na bieżąco, nigdy nagrywany. Wyłączony: rysowana fala."))
                    }
                    .disabled(!preferences.showNowPlaying)
                    if preferences.showNowPlaying, preferences.realEqualizer, equalizerHearsNothing {
                        problem(
                            tr("Hears nothing. Allow Wysepka to record system audio.",
                               "Nic nie słyszy. Zezwól Wysepce nagrywać dźwięk systemu."),
                            pane: "Privacy_ScreenCapture")
                    }
                }
                Toggle(tr("Title when the track changes", "Tytuł przy zmianie utworu"), isOn: $preferences.showTrackChanges)
                    .disabled(!preferences.showNowPlaying)
                Toggle(tr("Volume", "Głośność"), isOn: $preferences.showVolume)
                Toggle(tr("Charging and low battery", "Ładowanie i niski stan baterii"), isOn: $preferences.showBattery)
                Toggle(tr("Headphones and speakers", "Słuchawki i głośniki"), isOn: $preferences.showAudioDevices)
                Toggle(tr("Unlocking the Mac", "Odblokowanie Maca"), isOn: $preferences.showUnlock)
            }

            Section {
                Toggle(isOn: $preferences.replaceSystemOverlay) {
                    Text(tr("Replace the system overlay", "Zastąp systemowy wskaźnik"))
                    Text(tr(
                        "Volume and brightness keys show only the island.",
                        "Klawisze głośności i jasności pokazują tylko wysepkę."))
                }
                .onChange(of: preferences.replaceSystemOverlay) { _, isOn in
                    if isOn { MediaKeyTap.requestPermission() }
                }
                if preferences.replaceSystemOverlay, !hasPermission {
                    problem(
                        tr("Needs the Accessibility permission. Already on? Remove Wysepka there and add it again.",
                           "Potrzebna zgoda w Dostępności. Jest włączona? Usuń tam Wysepkę i dodaj ponownie."),
                        pane: "Privacy_Accessibility")
                }
            } header: {
                Text(tr("Volume and brightness", "Głośność i jasność"))
            }

            Section(tr("Behaviour", "Zachowanie")) {
                Picker(tr("Open the island", "Otwieraj wysepkę"), selection: $preferences.openOn) {
                    Text(tr("On click", "Kliknięciem")).tag(Preferences.OpenOn.click)
                    Text(tr("On hover", "Po najechaniu")).tag(Preferences.OpenOn.hover)
                }
                Picker(tr("Display", "Ekran"), selection: $preferences.display) {
                    Text(tr("With the notch", "Z notchem")).tag(Preferences.Display.notched)
                    Text(tr("With the menu bar", "Z paskiem menu")).tag(Preferences.Display.primary)
                }
                Toggle(isOn: $preferences.swipeGestures) {
                    Text(tr("Trackpad gestures", "Gesty gładzika"))
                    Text(tr(
                        "Two fingers on the island: sideways changes the track, down opens, up closes.",
                        "Dwa palce na wysepce: w bok zmienia utwór, w dół otwiera, w górę zamyka."))
                }
                Toggle(tr("Haptic feedback", "Wibracje gładzika"), isOn: $preferences.haptics)
                Toggle(tr("Sound when a timer ends", "Dźwięk na koniec minutnika"), isOn: $preferences.timerSound)
                Toggle(tr("Show an empty pill on displays without a notch",
                          "Pusta pigułka na ekranach bez notcha"), isOn: $preferences.showIdlePill)
            }

            Section(tr("App", "Aplikacja")) {
                Toggle(tr("Open at login", "Otwieraj przy logowaniu"), isOn: $launchesAtLogin)
                    .onChange(of: launchesAtLogin) { _, isOn in setLogin(isOn) }
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.red)
                }
                Toggle(isOn: $preferences.showMenuBarIcon) {
                    Text(tr("Menu bar icon", "Ikona na pasku menu"))
                    Text(tr(
                        "Without it, open Wysepka again to get back here.",
                        "Bez niej wrócisz tu, otwierając Wysepkę ponownie."))
                }
                Button(tr("Quit Wysepka", "Zakończ Wysepkę")) { NSApplication.shared.terminate(nil) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 640)
        .onReceive(permissionCheck) { _ in
            hasPermission = MediaKeyTap.isPermitted
            equalizerHearsNothing = equalizer.hearsNothing
        }
    }

    private func setLogin(_ isOn: Bool) {
        let service = SMAppService.mainApp
        guard isOn != (service.status == .enabled) else { return }
        do {
            if isOn { try service.register() } else { try service.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            launchesAtLogin = service.status == .enabled
        }
    }

    private func problem(_ text: String, pane: String) -> some View {
        HStack {
            Label(text, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Spacer()
            Button(tr("Open System Settings", "Otwórz Ustawienia")) {
                let address = "x-apple.systempreferences:com.apple.preference.security?\(pane)"
                if let url = URL(string: address) { NSWorkspace.shared.open(url) }
            }
        }
    }
}
