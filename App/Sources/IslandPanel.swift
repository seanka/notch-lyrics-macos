import AppKit

/// The transparent window at the notch. It ignores every click and never takes the keyboard.
final class IslandPanel: NSPanel {
    init(view: IslandView) {
        super.init(contentRect: view.island.windowFrame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        isExcludedFromWindowsMenu = true
        level = NSWindow.Level(Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        // `fullScreenNone` keeps it out of full-screen apps. Set before the window is first shown and never changed:
        // in milestone 0, a change on a visible window took effect only after a switch or two.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        contentView = view
        setFrame(view.island.windowFrame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// macOS would otherwise push the window down below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// What macOS itself says about this window right now, for checking that it stays out of full-screen apps.
    func isListedOnScreen() -> Bool {
        Self.windowsOnScreen().contains { $0[kCGWindowNumber as String] as? Int == windowNumber }
    }

    /// A Dock window at layer 20 was there on every desktop and never in full screen, at least with Safari.
    static func dockIsListed() -> Bool {
        windowsOnScreen().contains {
            $0[kCGWindowOwnerName as String] as? String == "Dock" && $0[kCGWindowLayer as String] as? Int == 20
        }
    }

    private static func windowsOnScreen() -> [[String: Any]] {
        CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    }
}
