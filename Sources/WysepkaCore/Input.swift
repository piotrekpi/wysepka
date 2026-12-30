import Foundation

public enum SwipeDirection: Equatable, Sendable {
    case left, right, up, down
}

/// Turns two-finger trackpad scrolling into single swipes. Deltas follow the fingers:
/// positive x is to the right, positive y is towards the user.
public struct SwipeRecognizer: Sendable {
    private let threshold: Double
    private var x = 0.0
    private var y = 0.0
    private var fired = false

    public init(threshold: Double = 34) { self.threshold = threshold }

    public mutating func begin() {
        x = 0
        y = 0
        fired = false
    }

    /// Reports at most one swipe per gesture.
    public mutating func move(dx: Double, dy: Double) -> SwipeDirection? {
        guard !fired else { return nil }
        x += dx
        y += dy
        // A diagonal movement is not a decision yet.
        if abs(x) >= threshold, abs(x) > abs(y) * 1.5 {
            fired = true
            return x > 0 ? .right : .left
        }
        if abs(y) >= threshold, abs(y) > abs(x) * 1.5 {
            fired = true
            return y > 0 ? .down : .up
        }
        return nil
    }
}

/// Same steps as the volume and brightness keys: 16 of them, or 64 with Option-Shift.
public enum LevelStep {
    public static func next(from level: Double, up: Bool, fine: Bool) -> Double {
        let steps = fine ? 64.0 : 16.0
        let position = level * steps
        // The tolerance keeps a level that is already on the grid from being skipped.
        let target = up ? (position + 0.01).rounded(.down) + 1 : (position - 0.01).rounded(.up) - 1
        return min(1, max(0, target / steps))
    }
}
