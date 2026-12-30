import Foundation

/// Turns sound into the heights of a few equalizer bars, low tones first.
public struct SpectrumAnalyzer: Sendable {
    /// Samples looked at together. Enough to tell bass tones apart, short enough to feel instant.
    static let windowSize = 2048

    private let bands: [Range<Int>]
    private let hop: Int
    private let window: [Float]
    private let fourier = FourierTransform(size: windowSize)

    private var ring = [Float](repeating: 0, count: windowSize)
    private var position = 0
    private var fresh = 0

    private var bars: [Double]
    /// The loudest recent level. Quiet music fills the bars as well as loud music does.
    private var reference = Self.quietestReference
    private static let quietestReference = 0.35

    /// Whether anything but digital silence has arrived so far.
    public private(set) var hasHeardSound = false

    public init(barCount: Int, sampleRate: Double, framesPerSecond: Double = 30) {
        let rate = max(8000, sampleRate)
        hop = max(1, Int(rate / framesPerSecond))
        bars = [Double](repeating: 0, count: barCount)
        window = (0..<Self.windowSize).map {
            Float(0.5 - 0.5 * cos(2 * .pi * Double($0) / Double(Self.windowSize)))
        }

        // Hearing is logarithmic, so every bar covers the same musical interval.
        let lowest = 60.0
        let highest = min(12_000, rate * 0.45)
        let binWidth = rate / Double(Self.windowSize)
        var next = max(1, Int((lowest / binWidth).rounded()))
        bands = (1...barCount).map { index in
            let edge = lowest * pow(highest / lowest, Double(index) / Double(barCount))
            let end = max(next + 1, Int((edge / binWidth).rounded()))
            defer { next = end }
            return next..<end
        }
    }

    /// Returns new bar heights, 0 to 1, once enough new sound has arrived for another frame.
    public mutating func consume(_ samples: some Sequence<Float>) -> [Double]? {
        for sample in samples {
            ring[position] = sample
            position = (position + 1) % Self.windowSize
            fresh += 1
            if sample != 0 { hasHeardSound = true }
        }
        guard fresh >= hop else { return nil }
        fresh = 0
        update()
        return bars
    }

    private mutating func update() {
        let ordered = (0..<Self.windowSize).map {
            ring[(position + $0) % Self.windowSize] * window[$0]
        }
        let power = fourier.power(of: ordered)
        // Makes a sine wave of amplitude 1 come out as 1, given the shape of the window.
        let scale = 16 / (1.5 * Double(Self.windowSize * Self.windowSize))

        let levels = bands.enumerated().map { index, band -> Double in
            let sum = power[band].reduce(0) { $0 + Double($1) } * scale
            let decibels = 10 * log10(max(sum, 1e-12))
            // Music has less energy the higher the tone. This evens the bars out.
            let balanced = decibels + 3.5 * Double(index)
            return min(1, max(0, (balanced + 60) / 48))
        }
        reference = max(levels.max() ?? 0, Self.quietestReference, reference * 0.997)

        for (index, level) in levels.enumerated() {
            let target = pow(level / reference, 1.7)
            // Up at once with the beat, down gently.
            let speed = target > bars[index] ? 0.65 : 0.2
            bars[index] += (target - bars[index]) * speed
            if bars[index] < 0.001 { bars[index] = 0 }
        }
    }
}

/// Radix-2 fast Fourier transform.
struct FourierTransform: Sendable {
    private let size: Int
    private let reversed: [Int]
    private let cosines: [Float]
    private let sines: [Float]

    init(size: Int) {
        precondition(size > 1 && size & (size - 1) == 0, "size must be a power of two")
        self.size = size
        let bits = size.trailingZeroBitCount
        reversed = (0..<size).map { index in
            (0..<bits).reduce(0) { $0 | ((index >> $1) & 1) << (bits - 1 - $1) }
        }
        cosines = (0..<size / 2).map { Float(cos(2 * .pi * Double($0) / Double(size))) }
        sines = (0..<size / 2).map { Float(-sin(2 * .pi * Double($0) / Double(size))) }
    }

    /// Squared magnitudes of the lower half of the spectrum.
    func power(of samples: [Float]) -> [Float] {
        var real = reversed.map { samples[$0] }
        var imaginary = [Float](repeating: 0, count: size)
        var half = 1
        while half < size {
            let stride = size / (2 * half)
            var start = 0
            while start < size {
                for offset in 0..<half {
                    let (cosine, sine) = (cosines[offset * stride], sines[offset * stride])
                    let (upper, lower) = (start + offset, start + offset + half)
                    let turnedReal = real[lower] * cosine - imaginary[lower] * sine
                    let turnedImaginary = real[lower] * sine + imaginary[lower] * cosine
                    real[lower] = real[upper] - turnedReal
                    imaginary[lower] = imaginary[upper] - turnedImaginary
                    real[upper] += turnedReal
                    imaginary[upper] += turnedImaginary
                }
                start += 2 * half
            }
            half *= 2
        }
        return (0..<size / 2).map { real[$0] * real[$0] + imaginary[$0] * imaginary[$0] }
    }
}
