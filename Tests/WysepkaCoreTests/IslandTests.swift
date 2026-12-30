import XCTest
@testable import WysepkaCore

final class IslandTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

    // MARK: Notch

    func testNotchWidthComesFromTheAreasBesideIt() {
        let notch = NotchMetrics.detect(
            screenWidth: 1512, safeAreaTop: 32, leftAreaWidth: 663.5, rightAreaWidth: 663.5)
        XCTAssertEqual(notch, NotchMetrics(hasNotch: true, width: 185, height: 32, topInset: 0))
    }

    func testScreenWithoutNotchGetsAPill() {
        let notch = NotchMetrics.detect(
            screenWidth: 2560, safeAreaTop: 0, leftAreaWidth: nil, rightAreaWidth: nil)
        XCTAssertEqual(notch, .pill)
    }

    func testImplausibleAreasFallBackToTheUsualWidth() {
        let notch = NotchMetrics.detect(
            screenWidth: 1512, safeAreaTop: 32, leftAreaWidth: 0, rightAreaWidth: 0)
        XCTAssertEqual(notch.width, 185)
    }

    func testEveryStateFitsTheWindow() {
        let notches = [
            NotchMetrics.pill, NotchMetrics(hasNotch: true, width: 230, height: 38, topInset: 0),
        ]
        let modes: [IslandState.Mode] = [
            .idle, .live(.nowPlaying), .live(.timer),
            .banner(.volume(level: 1, muted: false)), .banner(.track(title: "a", artist: "b")),
            .banner(.audioDevice(name: "a", kind: .usb)), .banner(.timerFinished),
            .expanded(.media),
        ]
        for notch in notches {
            for mode in modes {
                let size = IslandLayout.size(for: mode, notch: notch, hovering: true)
                XCTAssertGreaterThanOrEqual(size.width, notch.width)
                XCTAssertGreaterThanOrEqual(size.height, notch.height)
                XCTAssertLessThan(size.width, IslandLayout.canvas.width - 40)
                XCTAssertLessThan(size.height + notch.topInset, IslandLayout.canvas.height - 40)
            }
        }
    }

    // MARK: Banners

    func testRepeatedVolumeKeyExtendsTheSameBanner() {
        var queue = BannerQueue()
        queue.present(.volume(level: 0.5, muted: false), now: at(0))
        queue.present(.volume(level: 0.6, muted: false), now: at(1))
        XCTAssertFalse(queue.advance(now: at(1.5)))
        XCTAssertEqual(queue.current, .volume(level: 0.6, muted: false))
        XCTAssertTrue(queue.advance(now: at(2.5)))
        XCTAssertNil(queue.current)
    }

    func testLessImportantBannerWaitsForItsTurn() {
        var queue = BannerQueue()
        queue.present(.battery(.pluggedIn, percent: 40), now: at(0))
        queue.present(.track(title: "Song", artist: "Artist"), now: at(1))
        XCTAssertEqual(queue.current?.kind, .battery)
        queue.advance(now: at(3))
        XCTAssertEqual(queue.current?.kind, .track)
    }

    func testVolumeInterruptsABatteryWarningWhichThenReturns() {
        var queue = BannerQueue()
        queue.present(.battery(.low, percent: 20), now: at(0))
        queue.present(.volume(level: 0.5, muted: false), now: at(1))
        XCTAssertEqual(queue.current?.kind, .volume)
        queue.advance(now: at(3))
        XCTAssertEqual(queue.current, .battery(.low, percent: 20))
    }

    func testVolumeNeverHidesAFinishedTimer() {
        var queue = BannerQueue()
        queue.present(.timerFinished, now: at(0))
        queue.present(.volume(level: 0.5, muted: false), now: at(1))
        XCTAssertEqual(queue.current, .timerFinished)
        queue.dismiss(now: at(2))
        XCTAssertNil(queue.current, "a volume change is not worth showing late")
    }

    func testOldNewsIsDropped() {
        var queue = BannerQueue()
        queue.present(.timerFinished, now: at(0))
        queue.present(.track(title: "Song", artist: ""), now: at(1))
        queue.advance(now: at(30))
        XCTAssertNil(queue.current)
    }

    func testEqualWaitingBannersKeepTheirOrder() {
        var queue = BannerQueue()
        queue.present(.timerFinished, now: at(0))
        queue.present(.battery(.pluggedIn, percent: 40), now: at(1))
        queue.present(.audioDevice(name: "Buds", kind: .headphones), now: at(2))
        queue.dismiss(now: at(3))
        XCTAssertEqual(queue.current?.kind, .battery)
        queue.dismiss(now: at(4))
        XCTAssertEqual(queue.current?.kind, .audioDevice)
    }

    // MARK: State

    func testSecondActivityMovesToTheBubble() {
        var state = IslandState()
        XCTAssertEqual(state.mode, .idle)
        state.start(.nowPlaying)
        XCTAssertNil(state.bubble)
        state.start(.timer)
        XCTAssertEqual(state.mode, .live(.timer))
        XCTAssertEqual(state.bubble, .nowPlaying)
        state.bringToFront(.nowPlaying)
        XCTAssertEqual(state.mode, .live(.nowPlaying))
        XCTAssertEqual(state.bubble, .timer)
        state.present(.volume(level: 1, muted: false), now: at(0))
        XCTAssertNil(state.bubble, "a banner needs the room")
    }

    func testIslandOpensOnTheMatchingPage() {
        var state = IslandState()
        state.expand()
        XCTAssertEqual(state.mode, .expanded(.overview))
        state.collapse()
        state.start(.nowPlaying)
        state.present(.volume(level: 1, muted: false), now: at(0))
        state.expand()
        XCTAssertEqual(state.mode, .expanded(.media))
        state.collapse()
        state.present(.timerFinished, now: at(1))
        state.expand()
        XCTAssertEqual(state.mode, .expanded(.timer))
    }

    // MARK: Battery

    func testBatteryEvents() {
        func status(_ percent: Int, _ plugged: Bool) -> BatteryStatus {
            BatteryStatus(percent: percent, isPluggedIn: plugged, isCharging: plugged)
        }
        XCTAssertEqual(status(50, true).event(since: status(50, false)), .pluggedIn)
        XCTAssertEqual(status(50, false).event(since: status(50, true)), .unplugged)
        XCTAssertEqual(status(100, true).event(since: status(99, true)), .full)
        XCTAssertEqual(status(20, false).event(since: status(21, false)), .low)
        XCTAssertNil(status(19, false).event(since: status(20, false)))
        XCTAssertEqual(status(10, false).event(since: status(11, false)), .critical)
        XCTAssertNil(status(15, true).event(since: status(14, true)))
    }

    // MARK: Timer

    func testCountdownPausesAndExtends() {
        var timer = Countdown(duration: 60, now: at(0))
        XCTAssertEqual(timer.remaining(at: at(15)), 45)
        timer.toggle(now: at(15))
        XCTAssertEqual(timer.remaining(at: at(500)), 45)
        XCTAssertFalse(timer.isFinished(at: at(500)))
        timer.extend(by: 60, now: at(500))
        XCTAssertEqual(timer.total, 105)
        timer.toggle(now: at(500))
        XCTAssertEqual(timer.endsAt, at(605))
        XCTAssertTrue(timer.isFinished(at: at(605)))
    }

    func testTimeText() {
        XCTAssertEqual(TimeText.clock(247.9), "4:07")
        XCTAssertEqual(TimeText.clock(3729), "1:02:09")
        XCTAssertEqual(TimeText.countdown(59.2), "1:00")
        XCTAssertEqual(TimeText.countdown(0), "0:00")
        XCTAssertEqual(TimeText.clock(-3), "0:00")
    }

    // MARK: Input

    func testSwipeFiresOncePerGesture() {
        var swipe = SwipeRecognizer(threshold: 30)
        swipe.begin()
        XCTAssertNil(swipe.move(dx: -20, dy: 2))
        XCTAssertEqual(swipe.move(dx: -20, dy: 2), .left)
        XCTAssertNil(swipe.move(dx: -90, dy: 0))
        swipe.begin()
        XCTAssertEqual(swipe.move(dx: 3, dy: 40), .down)
    }

    func testDiagonalMovementIsNotASwipe() {
        var swipe = SwipeRecognizer(threshold: 30)
        swipe.begin()
        XCTAssertNil(swipe.move(dx: 40, dy: 40))
    }

    func testLevelSteps() {
        XCTAssertEqual(LevelStep.next(from: 0.5, up: true, fine: false), 0.5625)
        XCTAssertEqual(LevelStep.next(from: 0.5, up: false, fine: false), 0.4375)
        XCTAssertEqual(LevelStep.next(from: 0.51, up: true, fine: false), 0.5625)
        XCTAssertEqual(LevelStep.next(from: 0.51, up: false, fine: false), 0.5)
        XCTAssertEqual(LevelStep.next(from: 1, up: true, fine: true), 1)
        XCTAssertEqual(LevelStep.next(from: 0, up: false, fine: false), 0)

        var level = 0.0
        for _ in 0..<16 { level = LevelStep.next(from: Double(Float(level)), up: true, fine: false) }
        XCTAssertEqual(level, 1)
    }
}
