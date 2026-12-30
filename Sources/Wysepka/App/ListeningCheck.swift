import Foundation

/// Listens for a few seconds and writes down what the equalizer showed. Used in CI, and useful
/// when the bars do not move: `open Wysepka.app --args --listen <file>`.
@MainActor
enum ListeningCheck {
    static func run(writingTo url: URL) {
        let equalizer = Equalizer()
        equalizer.setEnabled(true)
        equalizer.setPlaying(true)
        var lines: [String] = []
        for _ in 0..<20 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            lines.append(equalizer.bars.map { String(format: "%.2f", $0) }.joined(separator: " "))
        }
        lines.append(equalizer.hasHeardSound ? "heard sound" : "heard nothing")
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}
