import AppKit
import SwiftUI
import WysepkaCore

/// What the island shows right now. Views read from here and report back through `actions`.
@MainActor
final class IslandModel: ObservableObject {
    struct Actions {
        var togglePlayPause: () -> Void = {}
        var nextTrack: () -> Void = {}
        var previousTrack: () -> Void = {}
        var seek: (TimeInterval) -> Void = { _ in }
        var openPlayer: () -> Void = {}
        var setVolume: (Double) -> Void = { _ in }
        var startTimer: (TimeInterval) -> Void = { _ in }
        var toggleTimer: () -> Void = {}
        var extendTimer: () -> Void = {}
        var cancelTimer: () -> Void = {}
        var openSettings: () -> Void = {}
    }

    @Published var notch = NotchMetrics.pill
    @Published private(set) var state = IslandState()
    @Published var isHovering = false
    /// Without a notch there is nothing to hide behind, so an idle pill can be turned off.
    @Published var hidesWhenIdle = false

    @Published var media: NowPlaying?
    @Published var artwork: NSImage?
    @Published var mediaTint = Palette.lagoon
    @Published var timer: Countdown?
    @Published var battery: BatteryStatus?
    @Published var output: AudioOutput?
    @Published var volume = 0.0

    let equalizer = Equalizer()
    var actions = Actions()
    private var advanceTask: Task<Void, Never>?

    var mode: IslandState.Mode { state.mode }

    var size: CGSize {
        let size = IslandLayout.size(for: mode, notch: notch, hovering: isHovering)
        return CGSize(width: size.width, height: size.height)
    }

    var isVisible: Bool {
        notch.hasNotch || !hidesWhenIdle || isHovering || mode != .idle
    }

    // MARK: Changes

    func update(_ change: (inout IslandState) -> Void) {
        withAnimation(Motion.shape) { change(&state) }
        scheduleAdvance()
    }

    func present(_ banner: Banner) { update { $0.present(banner, now: Date()) } }

    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        withAnimation(Motion.hover) { isHovering = hovering }
    }

    private func scheduleAdvance() {
        advanceTask?.cancel()
        guard let expiry = state.banners.expiresAt else { return }
        advanceTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, expiry.timeIntervalSinceNow) + 0.01))
            guard !Task.isCancelled else { return }
            self?.update { $0.advance(now: Date()) }
        }
    }
}

enum Motion {
    static let shape = Animation.spring(response: 0.42, dampingFraction: 0.76)
    static let hover = Animation.spring(response: 0.3, dampingFraction: 0.68)
}
