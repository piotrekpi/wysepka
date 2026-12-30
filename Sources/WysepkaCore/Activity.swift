import Foundation

/// Something that stays in the island for as long as it is going on.
public enum LiveActivity: String, Hashable, CaseIterable, Sendable {
    case nowPlaying
    case timer
}

public enum AudioDeviceKind: Equatable, Sendable {
    case headphones, speaker, display, airplay, usb, other
}

/// Something that happened just now and is shown for a moment.
public enum Banner: Equatable, Sendable {
    case volume(level: Double, muted: Bool)
    case brightness(level: Double)
    case battery(BatteryEvent, percent: Int)
    case audioDevice(name: String, kind: AudioDeviceKind)
    case track(title: String, artist: String)
    case unlocked
    case timerFinished

    public enum Kind: Hashable, Sendable {
        case volume, brightness, battery, audioDevice, track, unlocked, timerFinished
    }

    public var kind: Kind {
        switch self {
        case .volume: return .volume
        case .brightness: return .brightness
        case .battery: return .battery
        case .audioDevice: return .audioDevice
        case .track: return .track
        case .unlocked: return .unlocked
        case .timerFinished: return .timerFinished
        }
    }

    /// Higher wins when two banners compete for the island.
    var priority: Int {
        switch self {
        case .timerFinished: return 4
        case .battery(.low, _), .battery(.critical, _): return 3
        case .volume, .brightness: return 2
        case .battery, .audioDevice, .unlocked: return 1
        case .track: return 0
        }
    }

    public var duration: TimeInterval {
        switch self {
        case .volume, .brightness: return 1.4
        case .unlocked: return 1.6
        case .track: return 3
        case .audioDevice: return 2.8
        case .battery(.low, _), .battery(.critical, _): return 5
        case .battery: return 2.8
        case .timerFinished: return 30
        }
    }

    /// Volume and brightness describe a key press. Showing them late would be confusing.
    var canWait: Bool {
        switch self {
        case .volume, .brightness: return false
        default: return true
        }
    }
}
