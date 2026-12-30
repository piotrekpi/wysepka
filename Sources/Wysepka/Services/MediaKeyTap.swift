import AppKit
import ApplicationServices

/// Catches the volume and brightness keys before macOS does, so that the island can take the
/// place of the system overlay. Requires the Accessibility permission.
///
/// Only system-defined events are observed. Ordinary typing never reaches this code.
@MainActor
final class MediaKeyTap {
    enum Key: Int {
        case volumeUp = 0
        case volumeDown = 1
        case brightnessUp = 2
        case brightnessDown = 3
        case mute = 7
    }

    /// Returns whether the key was dealt with. If not, macOS handles it as usual.
    var onKey: ((Key, _ fine: Bool) -> Bool)?

    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    /// Keys whose press was swallowed, so that the release is swallowed too.
    private var held: Set<Int> = []

    private static let systemDefined: UInt32 = 14
    private static let mediaKeySubtype: Int16 = 8

    static var isPermitted: Bool { AXIsProcessTrusted() }

    /// Shows the system's own request if the permission has not been given yet.
    static func requestPermission() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    var isRunning: Bool { port != nil }

    @discardableResult
    func start() -> Bool {
        guard port == nil else { return true }
        guard Self.isPermitted else { return false }
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let tap = Unmanaged<MediaKeyTap>.fromOpaque(context).takeUnretainedValue()
            // The source is attached to the main run loop, so this is the main thread.
            let swallow = MainActor.assumeIsolated { tap.shouldSwallow(type, event) }
            return swallow ? nil : Unmanaged.passUnretained(event)
        }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(1) << CGEventMask(Self.systemDefined),
            callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        self.port = port
        self.source = source
        return true
    }

    func stop() {
        guard let port else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(port)
        self.port = nil
        source = nil
        held = []
    }

    private func shouldSwallow(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        }
        guard type.rawValue == Self.systemDefined,
              let event = NSEvent(cgEvent: event),
              event.subtype.rawValue == Self.mediaKeySubtype
        else { return false }

        let code = (event.data1 & 0xFFFF_0000) >> 16
        let isDown = (event.data1 & 0xFF00) >> 8 == 0x0A
        guard isDown else { return held.remove(code) != nil }

        guard let key = Key(rawValue: code) else { return false }
        let fine = event.modifierFlags.contains([.option, .shift])
        // Option on its own opens the matching System Settings pane. Leave that alone.
        if event.modifierFlags.contains(.option), !fine { return false }
        guard onKey?(key, fine) == true else { return false }
        held.insert(code)
        return true
    }
}
