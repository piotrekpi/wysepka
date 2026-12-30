import CoreGraphics
import Foundation

/// Brightness of the built-in display. There is no public API for this, so the private
/// DisplayServices framework is looked up at run time and may be missing.
struct BrightnessService {
    private typealias Getter = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Setter = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private let getter: Getter
    private let setter: Setter

    init?() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let library = dlopen(path, RTLD_LAZY),
              let get = dlsym(library, "DisplayServicesGetBrightness"),
              let set = dlsym(library, "DisplayServicesSetBrightness")
        else { return nil }
        getter = unsafeBitCast(get, to: Getter.self)
        setter = unsafeBitCast(set, to: Setter.self)
    }

    /// Nil when the lid is closed or this Mac has no display of its own.
    var level: Double? {
        guard let display = Self.builtInDisplay else { return nil }
        var value: Float = 0
        return getter(display, &value) == 0 ? Double(value) : nil
    }

    @discardableResult
    func set(_ level: Double) -> Bool {
        guard let display = Self.builtInDisplay else { return false }
        return setter(display, Float(min(1, max(0, level)))) == 0
    }

    private static var builtInDisplay: CGDirectDisplayID? {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &displays, &count) == .success else { return nil }
        return displays.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }
}
