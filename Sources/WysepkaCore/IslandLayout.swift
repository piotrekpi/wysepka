import Foundation

/// Sizes are computed rather than measured, so that the window can hit-test the island
/// without asking SwiftUI where it currently is.
public enum IslandLayout {
    public struct Size: Equatable, Sendable {
        public let width: Double
        public let height: Double
        public init(width: Double, height: Double) {
            self.width = width
            self.height = height
        }
    }

    /// Room for the largest state plus shadows. The window never changes size.
    public static let canvas = Size(width: 640, height: 260)
    public static let bubbleGap = 8.0

    public static func size(for mode: IslandState.Mode, notch: NotchMetrics, hovering: Bool) -> Size {
        let grow = hovering ? 1.0 : 0.0
        switch mode {
        case .idle:
            return Size(width: notch.width + 12 * grow, height: notch.height + 4 * grow)
        case .live(let activity):
            return Size(
                width: notch.width + 2 * wing(for: activity, notch: notch) + 8 * grow,
                height: notch.height + 4 * grow
            )
        case .banner(let banner):
            return Size(
                width: notch.width + 2 * wing(for: banner),
                height: notch.height + dropHeight(for: banner)
            )
        case .expanded:
            return Size(width: max(430, notch.width + 240), height: notch.height + 134)
        }
    }

    /// Width of the area on each side of the notch. Always symmetrical, the notch is centred.
    public static func wing(for activity: LiveActivity, notch: NotchMetrics) -> Double {
        switch activity {
        case .nowPlaying: return notch.height + 6
        case .timer: return 56
        }
    }

    public static func wing(for banner: Banner) -> Double {
        switch banner {
        case .volume, .brightness: return 96
        case .battery, .timerFinished: return 100
        case .audioDevice: return 56
        case .track: return 38
        case .unlocked: return 36
        }
    }

    /// Extra row below the notch, for banners with text of unknown length.
    public static func dropHeight(for banner: Banner) -> Double {
        switch banner {
        case .track, .audioDevice: return 28
        default: return 0
        }
    }

    public static func bubbleDiameter(notch: NotchMetrics) -> Double { notch.height - 2 }
}
