import AppKit
import LyricsLibrary
import ServiceManagement

/// The icon in the menu bar and its menu.
final class StatusMenu: NSObject, NSMenuDelegate {
    var openSettings: () -> Void = {}

    private let engine: Engine
    private let login: LoginItem
    private var item: NSStatusItem?

    init(engine: Engine, login: LoginItem = LoginItem()) {
        self.engine = engine
        self.login = login
    }

    /// Puts the icon in the menu bar.
    func show() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.item = item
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
        if engine.display.cue != nil, engine.found?.isUnsure == true { add(to: menu, "The timing may be wrong") }
        if engine.found == nil, let why = engine.explanation { add(to: menu, why.prefix(1).uppercased() + why.dropFirst()) }
        menu.addItem(.separator())

        let hide = add(to: menu, engine.state.isHiddenByUser ? "Show Lyrics" : "Hide Lyrics", #selector(toggleHidden))
        if let shortcut = engine.shortcut {
            hide.keyEquivalent = shortcut.key == "Space" ? " " : shortcut.key.lowercased()
            hide.keyEquivalentModifierMask = shortcut.flags
        }
        menu.addItem(.separator())
        addSongItems(to: menu)

        if let output = engine.output {
            add(to: menu, "\(output.name): \(delayText(engine.delay))")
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
        add(to: menu, "Highlight Words", #selector(toggleHighlight)).state = engine.highlightsWords ? .on : .off
        if engine.highlightsWords, engine.found?.version.lyrics.timing == .lines { add(to: menu, "This song has no times for single words") }
        add(to: menu, "Look Up New Songs Online", #selector(toggleLookups)).state = engine.looksUpOnline ? .on : .off
        add(to: menu, "Clear Saved Lyrics…", #selector(clear))
        add(to: menu, "Settings…", #selector(settings))
        menu.addItem(.separator())
        addLoginItem(to: menu)
        menu.addItem(.separator())
        add(to: menu, "Keep an Event Log on This Mac", #selector(toggleLog)).state = engine.log.writesByItself ? .on : .off
        if engine.log.writesByItself, engine.log.problem != nil { add(to: menu, "The event log cannot be saved right now") }
        add(to: menu, "Save Event Log", #selector(saveLog))
        menu.addItem(.separator())
        add(to: menu, "Quit Notch Lyrics", #selector(quit))
    }

    /// Asked anew every time, because it can change in System Settings.
    private func addLoginItem(to menu: NSMenu) {
        switch login.state {
        case .on: add(to: menu, "Open at Login", #selector(toggleLogin)).state = .on
        case .off: add(to: menu, "Open at Login", #selector(toggleLogin))
        case .needsApproval: add(to: menu, "Open at Login: Allow in System Settings…", #selector(allowLogin)).state = .mixed
        case .notInstalled: add(to: menu, "Open at Login: only for the copy in Applications")
        }
    }

    /// What can be corrected in the song that is playing.
    private func addSongItems(to menu: NSMenu) {
        let before = menu.numberOfItems
        defer { if menu.numberOfItems > before { menu.addItem(.separator()) } }

        if engine.state.lyrics == .hiddenForSong {
            add(to: menu, "Show Lyrics for This Song", #selector(ownChoice))
            return
        }
        guard engine.found != nil || engine.state.lyrics == .instrumental else { return }

        switch engine.wrongLyrics {
        case .ready:
            add(to: menu, "Wrong Lyrics", #selector(wrongLyrics)).toolTip = engine.explanation.map { "Chosen because: \($0)" }
        case .searching:
            add(to: menu, "Looking for Other Lyrics")
        case .noneLeft:
            add(to: menu, "No other lyrics fit this song")
            if engine.found != nil { add(to: menu, "Hide Lyrics for This Song", #selector(hideSong)) }
        case .failed:
            add(to: menu, engine.looksUpOnline ? "Could not reach the lyrics service" : "Other lyrics need online lookup")
            add(to: menu, "Wrong Lyrics", #selector(wrongLyrics))
        }
        guard let found = engine.found else { return }
        if found.isUsersChoice { add(to: menu, "Back to the App's Choice", #selector(ownChoice)) }
        add(to: menu, "This song: \(delayText(found.shift, digits: 1))")
        add(to: menu, "Lyrics Earlier in This Song", #selector(earlierInSong))
        add(to: menu, "Lyrics Later in This Song", #selector(laterInSong))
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
    @objc private func wrongLyrics() { engine.showOtherLyrics() }
    @objc private func hideSong() { engine.hideLyricsForSong() }
    @objc private func ownChoice() { engine.useOwnChoice() }
    @objc private func earlierInSong() { engine.moveLyricsInSong(by: -LyricsService.shiftStep) }
    @objc private func laterInSong() { engine.moveLyricsInSong(by: LyricsService.shiftStep) }
    @objc private func toggleHighlight() { engine.setHighlightsWords(!engine.highlightsWords) }
    @objc private func toggleLookups() { engine.setLooksUpOnline(!engine.looksUpOnline) }
    @objc private func toggleLog() { engine.setSavesLog(!engine.log.writesByItself) }
    @objc private func allowLogin() { SMAppService.openSystemSettingsLoginItems() }
    @objc private func settings() { openSettings() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func toggleLogin() {
        do {
            try login.turn(login.state == .off)
        } catch {
            // macOS also reports an error if the user turned it off in System Settings before.
            if login.state == .needsApproval { allowLogin() } else { NSAlert(error: error).runModal() }
        }
    }

    @objc private func changeTextSize(_ sender: NSMenuItem) {
        if let size = Preferences.TextSize(rawValue: sender.tag) { engine.setTextSize(size) }
    }

    @objc private func clear() {
        Task {
            let saved = await engine.savedCounts()
            let alert = Self.clearQuestion(songs: saved.songs, corrections: saved.corrections)
            NSApp.activate()
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            do {
                try await engine.clearSavedLyrics(corrections: alert.suppressionButton?.state == .on)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    static func clearQuestion(songs: Int, corrections: Int) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = "Delete the saved lyrics of \(songs) song\(songs == 1 ? "" : "s")?"
        alert.informativeText = "They are a list of what you have played. Each song is looked up again the next time it plays. The event log also holds the numbers of these lyrics. The app deletes its log files after 14 days. Copies you saved stay until you delete them."
        alert.addButton(withTitle: "Delete").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        if corrections > 0 {
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = "Also delete my corrections for \(corrections) song\(corrections == 1 ? "" : "s")"
        }
        return alert
    }

    @objc private func saveLog() {
        do {
            NSWorkspace.shared.activateFileViewerSelecting([try engine.log.save()])
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
