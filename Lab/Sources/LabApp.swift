import AppKit
import SwiftUI

@main
final class LabApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = LabModel()
    private var window: NSWindow?

    static func main() {
        let app = NSApplication.shared
        let delegate = LabApp()
        app.delegate = delegate
        app.mainMenu = makeMenu()
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        showWindow()
    }

    /// Opening the app again from Finder brings its window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.terminate(nil)
    }

    private func showWindow() {
        if window == nil {
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 760, height: 580),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "Notch Lyrics Lab"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: ControlWindow(model: model))
            window.delegate = self
            window.center()
            window.setFrameAutosaveName("Lab")
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    /// The app has no visible menu bar, but copy, paste, close and quit work only if there is a menu.
    private static func makeMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")

        let menu = NSMenu()
        for submenu in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = submenu
            menu.addItem(item)
        }
        return menu
    }
}
