import Foundation

public struct Countdown: Equatable, Sendable {
    private enum Phase: Equatable, Sendable {
        case running(endsAt: Date)
        case paused(remaining: TimeInterval)
    }

    public private(set) var total: TimeInterval
    private var phase: Phase

    public init(duration: TimeInterval, now: Date) {
        total = duration
        phase = .running(endsAt: now.addingTimeInterval(duration))
    }

    public var isRunning: Bool {
        if case .running = phase { return true }
        return false
    }

    public var endsAt: Date? {
        if case .running(let date) = phase { return date }
        return nil
    }

    public func remaining(at now: Date) -> TimeInterval {
        switch phase {
        case .running(let endsAt): return max(0, endsAt.timeIntervalSince(now))
        case .paused(let remaining): return remaining
        }
    }

    /// 1 at the start, 0 at the end.
    public func fractionLeft(at now: Date) -> Double {
        total > 0 ? min(1, remaining(at: now) / total) : 0
    }

    public func isFinished(at now: Date) -> Bool { isRunning && remaining(at: now) <= 0 }

    public mutating func toggle(now: Date) {
        switch phase {
        case .running: phase = .paused(remaining: remaining(at: now))
        case .paused(let remaining): phase = .running(endsAt: now.addingTimeInterval(remaining))
        }
    }

    public mutating func extend(by seconds: TimeInterval, now: Date) {
        let left = remaining(at: now) + seconds
        total = max(total, left)
        phase = isRunning ? .running(endsAt: now.addingTimeInterval(left)) : .paused(remaining: left)
    }
}

public enum TimeText {
    /// `4:07`, `1:02:09`
    public static func clock(_ seconds: TimeInterval) -> String {
        format(Int(max(0, seconds)))
    }

    /// Rounds up, so a one minute countdown starts at 1:00 and reaches 0:00 when it is over.
    public static func countdown(_ seconds: TimeInterval) -> String {
        format(Int(max(0, seconds).rounded(.up)))
    }

    private static func format(_ total: Int) -> String {
        let (hours, minutes, seconds) = (total / 3600, total / 60 % 60, total % 60)
        let tail = seconds < 10 ? "0\(seconds)" : "\(seconds)"
        guard hours > 0 else { return "\(minutes):\(tail)" }
        return "\(hours):\(minutes < 10 ? "0" : "")\(minutes):\(tail)"
    }
}
