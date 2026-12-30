import SwiftUI

/// The outline of the island.
///
/// Under a notch the top corners curve outwards into the screen edge, which `top < 0`
/// describes. A floating pill has ordinary rounded corners, `top > 0`.
struct IslandShape: Shape {
    var top: CGFloat
    var bottom: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(top, bottom) }
        set { (top, bottom) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let limit = min(rect.width, rect.height) / 2
        let bottom = min(max(0, bottom), limit)
        let corner = min(max(0, top), limit)
        let flare = max(0, -top)

        var path = Path()
        path.move(to: CGPoint(x: rect.minX - flare + corner, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX + flare - corner, y: rect.minY))
        path.addArc(
            tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
            tangent2End: CGPoint(x: rect.maxX, y: rect.midY), radius: max(flare, corner))
        path.addArc(
            tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.midX, y: rect.maxY), radius: bottom)
        path.addArc(
            tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.minX, y: rect.midY), radius: bottom)
        path.addArc(
            tangent1End: CGPoint(x: rect.minX, y: rect.minY),
            tangent2End: CGPoint(x: flare > 0 ? rect.minX - flare : rect.midX, y: rect.minY),
            radius: max(flare, corner))
        path.closeSubpath()
        return path
    }
}
