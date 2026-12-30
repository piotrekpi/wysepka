import XCTest
@testable import WysepkaCore

final class NowPlayingTests: XCTestCase {
    private func line(_ json: String) -> Data { Data(json.utf8) }

    func testSnapshotThenDiff() {
        var parser = NowPlayingStreamParser()
        let first = parser.consume(line: line("""
        {"type":"data","diff":false,"payload":{"title":"Tide","artist":"Harbour","album":"Coast",\
        "bundleIdentifier":"com.example.player","playing":true,"playbackRate":1,\
        "durationMicros":200000000,"elapsedTimeMicros":10000000,\
        "timestampEpochMicros":1000000000000,"artworkData":"AQID"}}
        """))
        let expected = NowPlaying(
            title: "Tide", artist: "Harbour", album: "Coast", bundleIdentifier: "com.example.player",
            isPlaying: true, duration: 200, elapsed: 10,
            timestamp: Date(timeIntervalSince1970: 1_000_000), rate: 1, artwork: Data([1, 2, 3]))
        XCTAssertEqual(first, .playing(expected))

        let second = parser.consume(line: line("""
        {"type":"data","diff":true,"payload":{"playing":false,"artworkData":null}}
        """))
        guard case .playing(let paused) = second else { return XCTFail("expected media") }
        XCTAssertEqual(paused.title, "Tide")
        XCTAssertFalse(paused.isPlaying)
        XCTAssertNil(paused.artwork)
    }

    func testEmptySnapshotMeansNothingPlays() {
        var parser = NowPlayingStreamParser()
        _ = parser.consume(line: line(#"{"type":"data","diff":false,"payload":{"title":"A","playing":true}}"#))
        XCTAssertEqual(parser.consume(line: line(#"{"type":"data","diff":false,"payload":{}}"#)), .nothing)
    }

    func testGarbageIsIgnored() {
        var parser = NowPlayingStreamParser()
        XCTAssertNil(parser.consume(line: line("not json")))
        XCTAssertNil(parser.consume(line: line("null")))
        XCTAssertNil(parser.consume(line: line(#"{"type":"other"}"#)))
    }

    func testBrowserHelperIsReportedAsTheBrowser() {
        var parser = NowPlayingStreamParser()
        let update = parser.consume(line: line("""
        {"type":"data","diff":false,"payload":{"title":"Clip","playing":true,\
        "bundleIdentifier":"com.apple.WebKit.GPU","parentApplicationBundleIdentifier":"com.apple.Safari"}}
        """))
        guard case .playing(let media) = update else { return XCTFail("expected media") }
        XCTAssertEqual(media.bundleIdentifier, "com.apple.Safari")
    }

    func testPositionRunsOnlyWhilePlaying() {
        let start = Date(timeIntervalSince1970: 0)
        var media = NowPlaying(title: "A", duration: 100, elapsed: 20, timestamp: start)
        XCTAssertEqual(media.position(at: start.addingTimeInterval(30)), 50)
        XCTAssertEqual(media.progress(at: start.addingTimeInterval(30)), 0.5)
        XCTAssertEqual(media.position(at: start.addingTimeInterval(500)), 100)
        media.isPlaying = false
        XCTAssertEqual(media.position(at: start.addingTimeInterval(30)), 20)
    }

    func testLinesAreReassembledFromPieces() {
        var buffer = LineBuffer()
        XCTAssertEqual(buffer.append(Data("ab".utf8)), [])
        XCTAssertEqual(buffer.append(Data("c\n\nde\nf".utf8)), [Data("abc".utf8), Data("de".utf8)])
        XCTAssertEqual(buffer.append(Data("\n".utf8)), [Data("f".utf8)])
    }
}
