import AppKit

/// The icon in the menu bar and its menu.
final class StatusMenu: NSObject, NSMenuDelegate {
    var openSettings: () -> Void = {}

    private let engine: Engine
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    init(engine: Engine) {
        self.engine = engine
        super.init()
        item.autosaveName = "NotchLyrics"
        item.button?.image = NSImage(systemSymbolName: "text.quote", accessibilityDescription: "Notch Lyrics")
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
    }

    /// Built anew every time it opens, so it always shows the present state.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(to: menu, engine.drawsAtNotch ? engine.display.statusText : "Off. Turn on in Settings.")
        if engine.display.cue != nil, engine.isUnsure { add(to: menu, "The timing may be wrong") }
        menu.addItem(.separator())

        let hide = add(to: menu, engine.state.isHiddenByUser ? "Show Lyrics" : "Hide Lyrics", #selector(toggleHidden))
        if let shortcut = engine.shortcut {
            hide.keyEquivalent = shortcut.key == "Space" ? " " : shortcut.key.lowercased()
            hide.keyEquivalentModifierMask = shortcut.flags
        }
        menu.addItem(.separator())

        if let output = engine.output {
            add(to: menu, "\(output.name): \(delayText(engine.state.delay))")
            add(to: menu, "Lyrics Earlier on This Output", #selector(earlier))
            add(to: menu, "Lyrics Later on This Output", #selector(later))
        }
        let sizes = NSMenu()
        sizes.autoenablesItems = false
        for size in Preferences.TextSize.allCases {
            let choice = add(to: sizes, "\(size.rawValue) pt", #selector(changeTextSize))
            choice.tag = size.rawValue
            choice.state = size == engine.textSize ? .on : .off
        }
        add(to: menu, "Text Size").submenu = sizes
        menu.items.last?.isEnabled = true
        add(to: menu, "Settings…", #selector(settings))
        menu.addItem(.separator())
        add(to: menu, "Save Event Log", #selector(saveLog))
        add(to: menu, "Quit Notch Lyrics", #selector(quit))
    }

    /// Without an action, the item only tells something.
    @discardableResult
    private func add(to menu: NSMenu, _ title: String, _ action: Selector? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = action != nil
        menu.addItem(item)
        return item
    }

    @objc private func toggleHidden() { engine.toggleHidden() }
    @objc private func earlier() { engine.moveLyrics(by: -Engine.delayStep) }
    @objc private func later() { engine.moveLyrics(by: Engine.delayStep) }
    @objc private func settings() { openSettings() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func changeTextSize(_ sender: NSMenuItem) {
        if let size = Preferences.TextSize(rawValue: sender.tag) { engine.setTextSize(size) }
    }

    @objc private func saveLog() {
        do {
            NSWorkspace.shared.activateFileViewerSelecting([try engine.log.save()])
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
