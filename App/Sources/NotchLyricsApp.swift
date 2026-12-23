import AppKit
import SwiftUI

@main
final class NotchLyricsApp: NSObject, NSApplicationDelegate {
    private let engine = Engine()
    private var menu: StatusMenu?
    private var settings: NSWindow?

    static func main() {
        let app = NSApplication.shared
        let delegate = NotchLyricsApp()
        app.delegate = delegate
        app.mainMenu = makeMenu()
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        engine.start()
        let menu = StatusMenu(engine: engine)
        menu.openSettings = { [unowned self] in showSettings() }
        menu.show()
        self.menu = menu
        if !Preferences.drawsAtNotch { showSettings() }
    }

    /// Opening the app again from Finder shows the settings, in case the menu bar has no room for the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    private func showSettings() {
        if settings == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(engine: engine)))
            window.title = "Notch Lyrics"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            // It has no size yet, and would end up under the notch.
            if let view = window.contentView { window.setContentSize(view.fittingSize) }
            window.center()
            settings = window
        }
        settings?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        // If macOS does not let the app come forward, the window would open behind the others.
        settings?.orderFrontRegardless()
    }

    /// Never visible, but closing a window with ⌘W and quitting with ⌘Q need a menu.
    private static func makeMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "Quit Notch Lyrics", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        let menu = NSMenu()
        for submenu in [app, window] {
            let item = NSMenuItem()
            item.submenu = submenu
            menu.addItem(item)
        }
        return menu
    }
}
