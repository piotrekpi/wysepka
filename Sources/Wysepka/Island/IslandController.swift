import AppKit
import Combine
import SwiftUI
import WysepkaCore

/// Places the island on screen and turns mouse and trackpad input into actions.
///
/// The window is larger than the island and lets every click through, except while the
/// pointer is on the island itself.
@MainActor
final class IslandController {
    private let model: IslandModel
    private let preferences: Preferences
    private let panel: IslandPanel

    private var screen: NSScreen?
    private var monitors: [Any] = []
    private var exitTimer: Timer?
    private var openTask: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var swipe = SwipeRecognizer()

    init(model: IslandModel, preferences: Preferences) {
        self.model = model
        self.preferences = preferences
        panel = IslandPanel(content: IslandRootView(model: model))
    }

    func start() {
        place()
        panel.orderFrontRegardless()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }

        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: moves, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }) { monitors.append(monitor) }

        // The global monitor misses events that go to our own settings window.
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: moves, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.pointerMoved() }
            return event
        }) { monitors.append(monitor) }

        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.clicked(event) == true } ? nil : event
        }) { monitors.append(monitor) }

        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.scrolled(event) }
            return event
        }) { monitors.append(monitor) }
    }

    // MARK: Position

    func place() {
        let screens = NSScreen.screens
        let notched = screens.first { $0.safeAreaInsets.top > 0 }
        // The first screen is the one with the menu bar.
        guard let target = preferences.display == .notched ? notched ?? screens.first : screens.first
        else { return }
        screen = target
        model.notch = NotchMetrics.detect(
            screenWidth: target.frame.width,
            safeAreaTop: target.safeAreaInsets.top,
            leftAreaWidth: target.auxiliaryTopLeftArea.map { Double($0.width) },
            rightAreaWidth: target.auxiliaryTopRightArea.map { Double($0.width) })
        // Beside a real notch the screen is black in full screen. A pill would cover the content.
        panel.showsInFullScreen = model.notch.hasNotch
        let canvas = CGSize(width: IslandLayout.canvas.width, height: IslandLayout.canvas.height)
        let origin = CGPoint(
            x: target.frame.midX - canvas.width / 2, y: target.frame.maxY - canvas.height)
        panel.setFrame(NSRect(origin: origin, size: canvas), display: true)
    }

    // MARK: Pointer

    private func islandFrame() -> NSRect? {
        guard let screen else { return nil }
        let size = model.size
        let inset = CGFloat(model.notch.topInset)
        let top = screen.frame.maxY - inset
        // Reaches past the screen edge, where the pointer stops when pushed all the way up.
        return NSRect(
            x: screen.frame.midX - size.width / 2, y: top - size.height,
            width: size.width, height: size.height + inset + 2)
    }

    private func bubbleFrame() -> NSRect? {
        guard model.state.bubble != nil, let island = islandFrame() else { return nil }
        let diameter = CGFloat(IslandLayout.bubbleDiameter(notch: model.notch))
        let inset = CGFloat(model.notch.topInset)
        return NSRect(
            x: island.maxX + CGFloat(IslandLayout.bubbleGap), y: island.maxY - 4 - inset - diameter,
            width: diameter, height: diameter + inset + 4)
    }

    private func pointerMoved() {
        // While a button is held, a dragged slider keeps the island open and a window dragged
        // past the top of the screen does not wake it.
        guard NSEvent.pressedMouseButtons & 1 == 0 else { return }
        let point = NSEvent.mouseLocation
        let onIsland = islandFrame()?.contains(point) == true
        let onBubble = bubbleFrame()?.contains(point) == true
        let inside = onIsland || onBubble

        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        guard inside != (exitTimer != nil) else { return }
        inside ? entered() : left()
    }

    private func entered() {
        // Global monitors are silent while the pointer is over our own window.
        let timer = Timer(timeInterval: 0.06, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }
        RunLoop.main.add(timer, forMode: .common)
        exitTimer = timer

        closeTask?.cancel()
        model.setHovering(true)
        if !model.state.isExpanded { tap(.alignment) }
        guard preferences.openOn == .hover, !model.state.isExpanded else { return }
        openTask = after(0.22) { $0.expand() }
    }

    private func left() {
        exitTimer?.invalidate()
        exitTimer = nil
        openTask?.cancel()
        model.setHovering(false)
        guard model.state.isExpanded else { return }
        closeTask = after(0.35) { $0.model.update { $0.collapse() } }
    }

    private func after(_ seconds: Double, _ action: @escaping (IslandController) -> Void) -> Task<Void, Never> {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            action(self)
        }
    }

    // MARK: Clicks and gestures

    /// Returns whether the click opened something and must not reach the views.
    private func clicked(_ event: NSEvent) -> Bool {
        guard event.window === panel, !model.state.isExpanded else { return false }
        if bubbleFrame()?.contains(NSEvent.mouseLocation) == true, let activity = model.state.bubble {
            model.update { $0.bringToFront(activity) }
            return true
        }
        expand()
        return true
    }

    private func expand() {
        guard !model.state.isExpanded else { return }
        tap(.levelChange)
        model.update { state in
            state.expand()
            if state.banners.current == .timerFinished { state.dismissBanner(now: Date()) }
        }
    }

    private func scrolled(_ event: NSEvent) {
        guard preferences.swipeGestures, event.window === panel, event.hasPreciseScrollingDeltas,
              event.momentumPhase.isEmpty
        else { return }
        if event.phase.contains(.began) { swipe.begin() }
        // With natural scrolling the content follows the fingers, otherwise it moves against them.
        let sign = event.isDirectionInvertedFromDevice ? 1.0 : -1.0
        guard let direction = swipe.move(
            dx: sign * event.scrollingDeltaX, dy: sign * event.scrollingDeltaY)
        else { return }

        switch direction {
        case .down: expand()
        case .up: model.update { $0.collapse() }
        case .left where model.media != nil:
            tap(.levelChange)
            model.actions.nextTrack()
        case .right where model.media != nil:
            tap(.levelChange)
            model.actions.previousTrack()
        case .left, .right: break
        }
    }

    private func tap(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        guard preferences.haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}
