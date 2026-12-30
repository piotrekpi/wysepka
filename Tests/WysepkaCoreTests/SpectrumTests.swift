import XCTest
@testable import WysepkaCore

final class SpectrumTests: XCTestCase {
    private func sine(_ frequency: Double, amplitude: Double = 0.5, seconds: Double = 0.5, rate: Double = 48_000) -> [Float] {
        (0..<Int(seconds * rate)).map { Float(amplitude * sin(2 * .pi * frequency * Double($0) / rate)) }
    }

    /// Feeds sound in the small pieces in which the system delivers it.
    private func play(_ samples: [Float], into analyzer: inout SpectrumAnalyzer) -> [[Double]] {
        stride(from: 0, to: samples.count, by: 512).compactMap {
            analyzer.consume(samples[$0..<min($0 + 512, samples.count)])
        }
    }

    func testTransformFindsASingleTone() {
        let samples = (0..<64).map { Float(cos(2 * .pi * 5 * Double($0) / 64)) }
        let power = FourierTransform(size: 64).power(of: samples)
        XCTAssertEqual(power[5], 1024, accuracy: 0.1)
        for (bin, value) in power.enumerated() where bin != 5 { XCTAssertEqual(value, 0, accuracy: 0.01) }
    }

    func testEachToneMovesItsOwnBar() {
        for (frequency, bar) in [(100.0, 0), (300, 1), (900, 2), (2500, 3), (8000, 4)] {
            for rate in [44_100.0, 48_000, 96_000] {
                var analyzer = SpectrumAnalyzer(barCount: 5, sampleRate: rate)
                let bars = play(sine(frequency, rate: rate), into: &analyzer).last!
                XCTAssertEqual(bars.indices.max { bars[$0] < bars[$1] }, bar, "\(frequency) Hz at \(rate)")
                XCTAssertGreaterThan(bars[bar], 0.8)
            }
        }
    }

    func testQuietMusicIsVisible() {
        var analyzer = SpectrumAnalyzer(barCount: 5, sampleRate: 48_000)
        let bars = play(sine(300, amplitude: 0.02), into: &analyzer).last!
        XCTAssertGreaterThan(bars[1], 0.5)
    }

    func testBarsFallWhenTheSoundStops() {
        var analyzer = SpectrumAnalyzer(barCount: 5, sampleRate: 48_000)
        _ = play(sine(300), into: &analyzer)
        let silence = play([Float](repeating: 0, count: 48_000), into: &analyzer)
        XCTAssertGreaterThan(silence.first![1], 0.5, "not all at once")
        XCTAssertLessThan(silence.last!.max()!, 0.02)
    }

    func testSilenceIsRecognised() {
        var analyzer = SpectrumAnalyzer(barCount: 5, sampleRate: 48_000)
        let bars = play([Float](repeating: 0, count: 9600), into: &analyzer).last!
        XCTAssertEqual(bars, [0, 0, 0, 0, 0])
        XCTAssertFalse(analyzer.hasHeardSound)
        _ = analyzer.consume([0.001])
        XCTAssertTrue(analyzer.hasHeardSound)
    }

    func testAboutThirtyFramesPerSecondAtAnyRate() {
        for rate in [8_000.0, 16_000, 44_100, 48_000, 192_000] {
            var analyzer = SpectrumAnalyzer(barCount: 5, sampleRate: rate)
            let frames = play(sine(200, seconds: 1, rate: rate), into: &analyzer)
            XCTAssertTrue((14...31).contains(frames.count), "\(frames.count) at \(rate)")
            XCTAssertTrue(frames.joined().allSatisfy { (0...1).contains($0) })
        }
    }
}
