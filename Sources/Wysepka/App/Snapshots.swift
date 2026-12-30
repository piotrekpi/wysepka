import AppKit
import SwiftUI
import WysepkaCore

/// Renders the island in all its states to PNG files. Used to check the layout in CI and to
/// make the pictures in the README: `Wysepka --snapshots <folder>`.
@MainActor
enum Snapshots {
    private typealias Prepare = @MainActor (IslandModel) -> Void
    private static let notch = NotchMetrics(hasNotch: true, width: 185, height: 32, topInset: 0)

    static func write(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let now = Date()

        func media(_ model: IslandModel) {
            model.media = NowPlaying(
                title: "Lantern Tide", artist: "Paper Harbour", album: "Low Water", isPlaying: true,
                duration: 214, elapsed: 83, timestamp: now)
            model.artwork = sampleCover()
            model.mediaTint = model.artwork?.readableTint ?? Palette.lagoon
            model.equalizer.showSample([0.62, 0.95, 0.5, 0.74, 0.34])
            model.update { $0.start(.nowPlaying) }
        }
        func timer(_ model: IslandModel) {
            model.timer = Countdown(duration: 600, now: now.addingTimeInterval(-218))
            model.update { $0.start(.timer) }
        }
        func banner(_ banner: Banner) -> Prepare { { $0.present(banner) } }

        let states: [(String, Prepare)] = [
            ("idle", { _ in }),
            ("music", media),
            ("timer", timer),
            ("music-and-timer", { timer($0); media($0) }),
            ("volume", banner(.volume(level: 0.62, muted: false))),
            ("brightness", banner(.brightness(level: 0.8))),
            ("charging", banner(.battery(.pluggedIn, percent: 64))),
            ("low-battery", banner(.battery(.low, percent: 20))),
            ("headphones", banner(.audioDevice(name: "Studio Buds", kind: .headphones))),
            ("track", { media($0); $0.present(.track(title: "Lantern Tide", artist: "Paper Harbour")) }),
            ("unlocked", banner(.unlocked)),
            ("timer-finished", banner(.timerFinished)),
            ("open-music", { media($0); $0.update { $0.expand() } }),
            ("open-music-empty", { $0.update { $0.expand(); $0.select(.media) } }),
            ("open-timer", { timer($0); $0.update { $0.expand() } }),
            ("open-timer-presets", { $0.update { $0.expand(); $0.select(.timer) } }),
            ("open-overview", { $0.update { $0.expand() } }),
        ]
        for (kind, metrics) in [("notch", notch), ("pill", NotchMetrics.pill)] {
            for (name, prepare) in states {
                let model = IslandModel()
                model.notch = metrics
                model.battery = BatteryStatus(percent: 64, isPluggedIn: true, isCharging: true)
                model.output = AudioOutput(name: "Studio Buds", kind: .headphones)
                model.volume = 0.62
                prepare(model)
                save(Stage(model: model), to: folder.appendingPathComponent("\(kind)-\(name).png"))
            }
        }
        saveSettings(to: folder.appendingPathComponent("settings.png"))
    }

    private static func save(_ view: some View, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage else {
            NSLog("Wysepka: could not render \(url.lastPathComponent)")
            return
        }
        write(NSBitmapImageRep(cgImage: image), to: url)
    }

    /// Forms are built from AppKit controls, which ImageRenderer cannot draw.
    private static func saveSettings(to url: URL) {
        let view = NSHostingView(rootView: SettingsView(preferences: Preferences(), equalizer: Equalizer()))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 640), styleMask: [.titled],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        write(bitmap, to: url)
    }

    private static func write(_ bitmap: NSBitmapImageRep, to url: URL) {
        do {
            try bitmap.representation(using: .png, properties: [:])?.write(to: url)
        } catch {
            NSLog("Wysepka: could not write \(url.path): \(error)")
        }
    }

    /// An invented cover, so that no real album is needed.
    private static func sampleCover() -> NSImage {
        NSImage(size: NSSize(width: 300, height: 300), flipped: false) { rect in
            NSGradient(
                starting: NSColor(red: 0.98, green: 0.55, blue: 0.36, alpha: 1),
                ending: NSColor(red: 0.36, green: 0.16, blue: 0.42, alpha: 1))?
                .draw(in: rect, angle: -90)
            NSColor(red: 1, green: 0.88, blue: 0.66, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: 95, y: 110, width: 110, height: 110)).fill()
            NSColor(red: 0.2, green: 0.1, blue: 0.3, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 300, height: 120).fill()
            return true
        }
    }

    /// The island on a stand-in for a desktop, with the camera housing drawn over it.
    private struct Stage: View {
        let model: IslandModel

        var body: some View {
            ZStack(alignment: .top) {
                LinearGradient(
                    colors: [
                        Color(red: 0.55, green: 0.78, blue: 0.83), Color(red: 0.16, green: 0.38, blue: 0.50),
                    ], startPoint: .top, endPoint: .bottom)
                Color.white.opacity(0.18).frame(height: model.notch.hasNotch ? 32 : 24)
                IslandRootView(model: model)
            }
            .frame(width: IslandLayout.canvas.width, height: IslandLayout.canvas.height)
        }
    }
}
