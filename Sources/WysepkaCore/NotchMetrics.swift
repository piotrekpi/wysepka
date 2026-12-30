import Foundation

/// Where the island lives on a given screen.
///
/// On a MacBook with a camera housing the island grows out of the real notch. On any other
/// display it becomes a small floating pill of similar proportions.
public struct NotchMetrics: Equatable, Sendable {
    public let hasNotch: Bool
    public let width: Double
    public let height: Double
    /// Gap between the top edge of the screen and the island.
    public let topInset: Double

    public init(hasNotch: Bool, width: Double, height: Double, topInset: Double) {
        self.hasNotch = hasNotch
        self.width = width
        self.height = height
        self.topInset = topInset
    }

    public static let pill = NotchMetrics(hasNotch: false, width: 104, height: 26, topInset: 4)

    /// - Parameters:
    ///   - safeAreaTop: height of the strip taken by the camera housing, 0 when there is none.
    ///   - leftAreaWidth: usable width to the left of the housing, if the system reports it.
    ///   - rightAreaWidth: usable width to the right of the housing, if the system reports it.
    public static func detect(
        screenWidth: Double,
        safeAreaTop: Double,
        leftAreaWidth: Double?,
        rightAreaWidth: Double?
    ) -> NotchMetrics {
        guard safeAreaTop > 0 else { return .pill }
        var width = 185.0
        if let left = leftAreaWidth, let right = rightAreaWidth {
            let measured = screenWidth - left - right
            // Anything outside this range is not a camera housing.
            if measured > 60, measured < screenWidth / 2 { width = measured }
        }
        return NotchMetrics(hasNotch: true, width: width, height: safeAreaTop, topInset: 0)
    }
}
