import Foundation
import WysepkaCore

/// Follows whatever is playing on this Mac, in any app.
///
/// Since macOS 15.4 only Apple's own processes may read this. The bundled adapter runs inside
/// the system's `/usr/bin/perl`, which is allowed to, and prints updates as JSON lines.
@MainActor
final class NowPlayingService {
    enum Command: Int {
        case togglePlayPause = 2
        case nextTrack = 4
        case previousTrack = 5
    }

    var onUpdate: ((NowPlaying?) -> Void)?

    private var stream: Process?
    private var restarts = 0
    private static let maxRestarts = 4

    private static let perl = URL(fileURLWithPath: "/usr/bin/perl")

    /// Script and framework paths, or nil when running outside the app bundle.
    private static let adapter: [String]? = {
        guard
            let script = Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl"),
            let framework = Bundle.main.privateFrameworksURL?
                .appendingPathComponent("MediaRemoteAdapter.framework"),
            FileManager.default.fileExists(atPath: framework.path)
        else { return nil }
        return [script.path, framework.path]
    }()

    var isRunning: Bool { stream != nil }

    func start() {
        guard stream == nil else { return }
        restarts = 0
        launch()
    }

    func stop() {
        guard let stream else { return }
        self.stream = nil
        (stream.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        stream.terminate()
        onUpdate?(nil)
    }

    func send(_ command: Command) { run(["send", String(command.rawValue)]) }

    func seek(to position: TimeInterval) {
        run(["seek", String(Int(max(0, position) * 1_000_000))])
    }

    private func run(_ arguments: [String]) {
        guard let adapter = Self.adapter else { return }
        let process = Process()
        process.executableURL = Self.perl
        process.arguments = adapter + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { NSLog("Wysepka: media command failed: \(error)") }
    }

    private func launch() {
        guard let adapter = Self.adapter else {
            NSLog("Wysepka: media adapter not found in the app bundle")
            return
        }
        let process = Process()
        let output = Pipe()
        process.executableURL = Self.perl
        process.arguments = adapter + ["stream", "--micros", "--debounce=60"]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        let reader = StreamReader()
        output.fileHandleForReading.readabilityHandler = { [weak self, weak process] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            // Only the newest of several updates that arrived together matters.
            guard let update = reader.read(chunk) else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, let process, self.stream === process else { return }
                    self.restarts = 0
                    switch update {
                    case .playing(let media): self.onUpdate?(media)
                    case .nothing: self.onUpdate?(nil)
                    }
                }
            }
        }
        process.terminationHandler = { [weak self] process in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.streamEnded(process) }
            }
        }

        do {
            try process.run()
            stream = process
        } catch {
            NSLog("Wysepka: could not start the media adapter: \(error)")
        }
    }

    private func streamEnded(_ process: Process) {
        guard stream === process else { return }
        stream = nil
        onUpdate?(nil)
        guard restarts < Self.maxRestarts else {
            NSLog("Wysepka: media adapter keeps exiting, giving up")
            return
        }
        restarts += 1
        let delay = pow(2, Double(restarts))
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.stream == nil, self.restarts > 0 else { return }
                self.launch()
            }
        }
    }
}

/// Used only from the pipe's handler, which is never called concurrently.
private final class StreamReader: @unchecked Sendable {
    private var buffer = LineBuffer()
    private var parser = NowPlayingStreamParser()

    func read(_ chunk: Data) -> NowPlayingStreamParser.Update? {
        var newest: NowPlayingStreamParser.Update?
        for line in buffer.append(chunk) {
            if let update = parser.consume(line: line) { newest = update }
        }
        return newest
    }
}
