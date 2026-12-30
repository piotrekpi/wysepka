import SwiftUI

@MainActor
final class Preferences: ObservableObject {
    enum OpenOn: String, CaseIterable { case click, hover }
    enum Display: String, CaseIterable { case notched, primary }

    @AppStorage("showNowPlaying") var showNowPlaying = true
    @AppStorage("realEqualizer") var realEqualizer = true
    @AppStorage("showTrackChanges") var showTrackChanges = true
    @AppStorage("showVolume") var showVolume = true
    @AppStorage("showBattery") var showBattery = true
    @AppStorage("showAudioDevices") var showAudioDevices = true
    @AppStorage("showUnlock") var showUnlock = true
    @AppStorage("replaceSystemOverlay") var replaceSystemOverlay = false

    @AppStorage("openOn") var openOn = OpenOn.click
    @AppStorage("display") var display = Display.notched
    @AppStorage("swipeGestures") var swipeGestures = true
    @AppStorage("haptics") var haptics = true
    @AppStorage("timerSound") var timerSound = true
    @AppStorage("showIdlePill") var showIdlePill = true
    @AppStorage("showMenuBarIcon") var showMenuBarIcon = true
}
