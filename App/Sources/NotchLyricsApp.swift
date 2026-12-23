import AppKit

@main
final class NotchLyricsApp: NSObject, NSApplicationDelegate {
    private let engine = Engine()
    private var menu: StatusMenu?
    private var settings: SettingsPresenter?

    static func main() {
        let app = NSApplication.shared
        let delegate = NotchLyricsApp()
        app.delegate = delegate
        app.mainMenu = makeMenu()
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        engine.start()
        let settings = SettingsPresenter(engine: engine)
        self.settings = settings
        let menu = StatusMenu(engine: engine)
        menu.openSettings = { settings.show() }
        menu.show()
        self.menu = menu
        if !Preferences.drawsAtNotch { settings.show() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Shutting down, restarting and logging out come with a reason. "Quit" in the menu does not.
        let why = NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason))
        engine.stop(byMac: why != nil)
    }

    /// Opening the app again from Finder shows the settings, in case the menu bar has no room for the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settings?.show()
        return false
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
