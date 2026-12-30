import AppKit
import SwiftUI

/// Colours of a small island: water, sand, coral and foam.
enum Palette {
    static let lagoon = Color(red: 0.25, green: 0.84, blue: 0.77)
    static let sand = Color(red: 0.98, green: 0.79, blue: 0.46)
    static let coral = Color(red: 1.00, green: 0.44, blue: 0.38)
    static let palm = Color(red: 0.45, green: 0.87, blue: 0.47)
    static let foam = Color(red: 0.93, green: 0.98, blue: 0.97)

    static let secondary = Color.white.opacity(0.62)
    static let track = Color.white.opacity(0.18)
    static let button = Color.white.opacity(0.12)
}

extension NSImage {
    /// The image's average colour, made bright enough to read on black.
    var readableTint: Color? {
        guard let image = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let average = NSColor(
            deviceRed: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
            blue: CGFloat(pixel[2]) / 255, alpha: 1)
        let saturation = average.saturationComponent
        return Color(
            hue: Double(average.hueComponent),
            // A grey cover should stay grey instead of picking up a random hue.
            saturation: saturation < 0.08 ? 0 : Double(min(0.75, max(0.35, saturation))),
            brightness: Double(max(0.88, average.brightnessComponent)))
    }
}
