import Foundation

public enum BatteryEvent: Equatable, Sendable {
    case pluggedIn, unplugged, full, low, critical
}

public struct BatteryStatus: Equatable, Sendable {
    public var percent: Int
    public var isPluggedIn: Bool
    public var isCharging: Bool

    public init(percent: Int, isPluggedIn: Bool, isCharging: Bool) {
        self.percent = percent
        self.isPluggedIn = isPluggedIn
        self.isCharging = isCharging
    }

    public static let lowLevel = 20
    public static let criticalLevel = 10

    /// What is worth telling the user about the step from `previous` to this status.
    public func event(since previous: BatteryStatus) -> BatteryEvent? {
        if isPluggedIn != previous.isPluggedIn { return isPluggedIn ? .pluggedIn : .unplugged }
        if isPluggedIn { return percent >= 100 && previous.percent < 100 ? .full : nil }
        if percent <= Self.criticalLevel, previous.percent > Self.criticalLevel { return .critical }
        if percent <= Self.lowLevel, previous.percent > Self.lowLevel { return .low }
        return nil
    }
}
