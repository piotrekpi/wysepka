import AppKit
import SwiftUI

/// A window that floats above the menu bar on every space and never activates the app.
final class IslandPanel: NSPanel {
    init(content: some View) {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        collectionBehavior = Self.everywhere
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        // Command-H is about the settings window, not about the island.
        canHide = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        ignoresMouseEvents = true
        appearance = NSAppearance(named: .darkAqua)

        let hosting = FirstClickHostingView(rootView: content)
        // Otherwise SwiftUI pushes everything out from under the notch.
        hosting.safeAreaRegions = []
        hosting.sizingOptions = []
        contentView = hosting
    }

    private static let everywhere: NSWindow.CollectionBehavior = [
        .canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary,
    ]

    var showsInFullScreen = true {
        didSet {
            collectionBehavior = showsInFullScreen
                ? Self.everywhere : [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// AppKit would otherwise move the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

/// Buttons react to the first click even though the app is never active.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
