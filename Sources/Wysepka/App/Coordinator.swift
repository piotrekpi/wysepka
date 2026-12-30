import AppKit
import Combine
import SwiftUI
import WysepkaCore

/// Connects the system services to the island.
@MainActor
final class Coordinator {
    let preferences = Preferences()
    let model = IslandModel()

    private let island: IslandController
    private let nowPlaying = NowPlayingService()
    private let audio = AudioOutputService()
    private let brightness = BrightnessService()
    private let keys = MediaKeyTap()
    private let battery = BatteryService()
    private let unlock = UnlockObserver()

    /// Called when the Accessibility permission arrives while the app is running.
    var onPermissionGranted: () -> Void = {}

    private var observers: Set<AnyCancellable> = []
    private var permissionTimer: Timer?
    private var hideMediaTask: Task<Void, Never>?
    private var timerTask: Task<Void, Never>?

    /// How long paused media stays in the island.
    private static let pausedMediaLinger = 20.0

    init() {
        island = IslandController(model: model, preferences: preferences)
    }

    func start(openSettings: @escaping () -> Void) {
        connectActions(openSettings: openSettings)
        connectServices()
        audio.start()
        model.output = audio.output
        model.volume = audio.level
        battery.start()
        unlock.start()
        island.start()
        applyPreferences()
        preferences.objectWillChange
            // The notification comes before the change itself.
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.applyPreferences() } }
            .store(in: &observers)
    }

    func stop() {
        nowPlaying.stop()
        keys.stop()
    }

    private func applyPreferences() {
        if preferences.showNowPlaying { nowPlaying.start() } else { nowPlaying.stop() }
        model.equalizer.setEnabled(preferences.showNowPlaying && preferences.realEqualizer)
        model.hidesWhenIdle = !preferences.showIdlePill
        island.place()
        updateKeyTap()
    }

    // MARK: Keys

    private func updateKeyTap() {
        permissionTimer?.invalidate()
        permissionTimer = nil
        guard preferences.replaceSystemOverlay else {
            keys.stop()
            return
        }
        guard !keys.start() else { return }
        let wasMissingPermission = !MediaKeyTap.isPermitted
        // There is no notification for a granted permission, so look again until it is there.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.keys.start() else { return }
                self.permissionTimer?.invalidate()
                self.permissionTimer = nil
                // Key presses may keep reaching the system overlay until the app starts afresh.
                // A running timer is worth more than that.
                if wasMissingPermission, self.model.timer == nil { self.onPermissionGranted() }
            }
        }
    }

    private func handle(_ key: MediaKeyTap.Key, fine: Bool) -> Bool {
        switch key {
        case .volumeUp, .volumeDown:
            guard audio.canSetVolume else { return false }
            let start = audio.isMuted ? 0 : audio.level
            audio.setVolume(LevelStep.next(from: start, up: key == .volumeUp, fine: fine))
        case .mute:
            guard audio.canSetVolume else { return false }
            audio.setMuted(!audio.isMuted)
        case .brightnessUp, .brightnessDown:
            guard let brightness, let level = brightness.level else { return false }
            let next = LevelStep.next(from: level, up: key == .brightnessUp, fine: fine)
            guard brightness.set(next) else { return false }
            model.present(.brightness(level: next))
            return true
        }
        model.volume = audio.level
        model.present(.volume(level: audio.level, muted: audio.isMuted))
        return true
    }

    // MARK: Services

    private func connectServices() {
        keys.onKey = { [weak self] key, fine in self?.handle(key, fine: fine) ?? false }
        nowPlaying.onUpdate = { [weak self] in self?.mediaChanged($0) }
        audio.onLevelChange = { [weak self] level, muted in
            guard let self else { return }
            model.volume = level
            // The slider in the open island already shows this.
            guard preferences.showVolume, !model.state.isExpanded else { return }
            model.present(.volume(level: level, muted: muted))
        }
        audio.onDeviceChange = { [weak self] output in
            guard let self else { return }
            model.output = output
            model.volume = audio.level
            model.equalizer.outputChanged()
            guard preferences.showAudioDevices, !output.name.isEmpty else { return }
            model.present(.audioDevice(name: output.name, kind: output.kind))
        }
        battery.onChange = { [weak self] status, event in
            guard let self else { return }
            model.battery = status
            guard preferences.showBattery, let event else { return }
            model.present(.battery(event, percent: status.percent))
        }
        unlock.onUnlock = { [weak self] in
            guard let self, preferences.showUnlock else { return }
            model.present(.unlocked)
        }
    }

    private func mediaChanged(_ media: NowPlaying?) {
        let previous = model.media
        model.media = media
        model.equalizer.setPlaying(media?.isPlaying == true)
        if media?.artwork != previous?.artwork {
            model.artwork = media?.artwork.flatMap(NSImage.init(data:))
            model.mediaTint = model.artwork?.readableTint ?? Palette.lagoon
        }

        hideMediaTask?.cancel()
        guard let media else {
            model.update { state in
                state.end(.nowPlaying)
                state.removeBanners(.track, now: Date())
            }
            return
        }
        if media.isPlaying {
            model.update { $0.start(.nowPlaying) }
            // Only when one track follows another, not when playback starts.
            if preferences.showTrackChanges, let previous, previous.isPlaying,
               !media.isSameTrack(as: previous), !model.state.isExpanded {
                model.present(.track(title: media.title, artist: media.artist))
            }
        } else {
            hideMediaTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Self.pausedMediaLinger))
                guard !Task.isCancelled else { return }
                self?.model.update { $0.end(.nowPlaying) }
            }
        }
    }

    // MARK: Actions

    private func connectActions(openSettings: @escaping () -> Void) {
        model.actions = IslandModel.Actions(
            togglePlayPause: { [weak self] in self?.nowPlaying.send(.togglePlayPause) },
            nextTrack: { [weak self] in self?.nowPlaying.send(.nextTrack) },
            previousTrack: { [weak self] in self?.nowPlaying.send(.previousTrack) },
            seek: { [weak self] in self?.seek(to: $0) },
            openPlayer: { [weak self] in self?.openPlayer() },
            setVolume: { [weak self] level in
                self?.audio.setVolume(level)
                self?.model.volume = level
            },
            startTimer: { [weak self] in self?.startTimer($0) },
            toggleTimer: { [weak self] in self?.changeTimer { $0.toggle(now: Date()) } },
            extendTimer: { [weak self] in self?.changeTimer { $0.extend(by: 60, now: Date()) } },
            cancelTimer: { [weak self] in self?.endTimer() },
            openSettings: { [weak self] in
                self?.model.update { $0.collapse() }
                openSettings()
            })
    }

    private func seek(to position: TimeInterval) {
        nowPlaying.seek(to: position)
        // Players confirm with a delay. Without this the bar would jump back for a moment.
        model.media?.elapsed = position
        model.media?.timestamp = Date()
    }

    private func openPlayer() {
        guard let identifier = model.media?.bundleIdentifier,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)
        else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        model.update { $0.collapse() }
    }

    // MARK: Timer

    private func startTimer(_ duration: TimeInterval) {
        model.timer = Countdown(duration: duration, now: Date())
        model.update { state in
            state.start(.timer)
            state.bringToFront(.timer)
        }
        watchTimer()
    }

    private func changeTimer(_ change: (inout Countdown) -> Void) {
        guard var timer = model.timer else { return }
        change(&timer)
        model.timer = timer
        watchTimer()
    }

    private func endTimer() {
        timerTask?.cancel()
        model.timer = nil
        model.update { $0.end(.timer) }
    }

    private func watchTimer() {
        timerTask?.cancel()
        guard let end = model.timer?.endsAt else { return }
        timerTask = Task { [weak self] in
            // This clock keeps counting while the Mac sleeps, like a kitchen timer would.
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            guard !Task.isCancelled, let self else { return }
            endTimer()
            model.present(.timerFinished)
            if preferences.timerSound { NSSound(named: "Glass")?.play() }
        }
    }
}
