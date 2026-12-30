import Foundation

/// Bars that follow the sound of the Mac. Separate from the island's model, so that thirty
/// updates a second redraw only the bars.
@MainActor
final class Equalizer: ObservableObject {
    static let barCount = 5
    private static let flat = [Double](repeating: 0, count: barCount)

    static var isSupported: Bool {
        if #available(macOS 14.4, *) { return true }
        return false
    }

    @Published private(set) var bars = Equalizer.flat
    /// Off means that views show a drawn wave instead.
    @Published private(set) var isEnabled = false
    /// Media has been playing for a while without a single sound arriving here. Usually the
    /// permission is missing. macOS does not say so.
    private(set) var hearsNothing = false

    private var isPlaying = false
    private var isRunning = false
    private(set) var hasHeardSound = false
    private var tap: AnyObject?
    private var stopTask: Task<Void, Never>?
    private var checkTask: Task<Void, Never>?

    func setEnabled(_ enabled: Bool) {
        let enabled = enabled && Self.isSupported
        if enabled != isEnabled { isEnabled = enabled }
        update()
    }

    /// Listens only while something plays.
    func setPlaying(_ playing: Bool) {
        guard playing != isPlaying else { return }
        isPlaying = playing
        update()
    }

    /// The tap is tied to the output device it was started with.
    func outputChanged() {
        guard isRunning else { return }
        stop()
        update()
    }

    func showSample(_ sample: [Double]) {
        isEnabled = true
        bars = sample
    }

    private func update() {
        stopTask?.cancel()
        if isEnabled, isPlaying {
            start()
        } else if isRunning, isEnabled {
            // Lets the bars come to rest, and does not restart between two tracks.
            stopTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                self?.stop()
            }
        } else {
            stop()
        }
    }

    private func start() {
        guard !isRunning, #available(macOS 14.4, *) else { return }
        isRunning = true
        hasHeardSound = false
        let tap = SystemAudioTap(barCount: Self.barCount) { [weak self] bars, hasHeardSound in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.show(bars, hasHeardSound) }
            }
        }
        self.tap = tap
        tap.start()
        checkTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled else { return }
            self?.checkHearing()
        }
    }

    private func stop() {
        checkTask?.cancel()
        if #available(macOS 14.4, *) { (tap as? SystemAudioTap)?.stop() }
        tap = nil
        isRunning = false
        bars = Self.flat
    }

    private func show(_ newBars: [Double], _ heard: Bool) {
        guard isRunning else { return }
        if heard {
            hasHeardSound = true
            hearsNothing = false
        }
        if newBars != bars { bars = newBars }
    }

    /// A tap stays silent after the permission is granted, so a silent one is replaced.
    private func checkHearing() {
        guard isRunning, isPlaying, !hasHeardSound else { return }
        hearsNothing = true
        stop()
        start()
    }
}
