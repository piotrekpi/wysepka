import AppKit

enum Relaunch {
    static let showSettings = "--settings"

    /// Quits and opens the app again once it is gone.
    @MainActor
    static func now(showingSettings: Bool) {
        let bundle = Bundle.main.bundlePath
        guard bundle.hasSuffix(".app") else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", #"while kill -0 "$0" 2>/dev/null; do sleep 0.1; done; open "$@""#,
            String(ProcessInfo.processInfo.processIdentifier), bundle,
        ] + (showingSettings ? ["--args", showSettings] : [])
        do {
            try process.run()
            NSApplication.shared.terminate(nil)
        } catch {
            NSLog("Wysepka: could not relaunch: \(error)")
        }
    }
}
