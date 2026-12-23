import AppKit
import LyricsCore
import LyricsLibrary

/// The icon in the menu bar and its menu.
final class StatusMenu: NSObject, NSMenuDelegate {
    var openSettings: () -> Void = {}
    /// What one press of Earlier or Later moves. Tests replace it, or a held Option key would change them.
    var step: () -> Double = { TimingStep.now }

    private let engine: Engine
    private var item: NSStatusItem?
    /// Those of the menu that is open.
    private var timing: [TimingRow] = []

    init(engine: Engine) {
        self.engine = engine
        super.init()
        engine.timingChanged = { [weak self] in self?.timing.forEach { $0.update() } }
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

    /// Built anew every time it opens, so it always shows the present state. Only what one needs while a song plays.
    /// Everything that is chosen once is in the settings.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if engine.drawsAtNotch {
            addStatus(to: menu)
            let hide = add(to: menu, engine.state.isHiddenByUser ? "Show Lyrics" : "Hide Lyrics", #selector(toggleHidden))
            if let shortcut = engine.shortcut {
                hide.keyEquivalent = shortcut.key == "Space" ? " " : shortcut.key.lowercased()
                hide.keyEquivalentModifierMask = shortcut.flags
            }
            menu.addItem(.separator())
            addSongItems(to: menu)
            addTiming(to: menu)
        } else {
            add(to: menu, "Off. Turn on in Settings.")
            menu.addItem(.separator())
        }
        add(to: menu, "Settings…", #selector(settings)).keyEquivalent = ","
        add(to: menu, "Quit Notch Lyrics", #selector(quit)).keyEquivalent = "q"
    }

    /// What is on the shelf, or why nothing is, and whether something is wrong.
    private func addStatus(to menu: NSMenu) {
        add(to: menu, engine.display.statusText)
        if engine.display.cue != nil, engine.found?.isUnsure == true { add(to: menu, "The timing may be wrong") }
        if engine.found == nil, let why = engine.explanation { add(to: menu, why.prefix(1).uppercased() + why.dropFirst()) }
        if engine.highlightsWords, engine.found?.version.lyrics.timing == .lines { add(to: menu, "This song has no times for single words") }
        switch engine.correctionsProblem {
        case .correctionsNotSaved: add(to: menu, "Your corrections cannot be saved right now")
        case .correctionsNotRead: add(to: menu, "Your corrections could not be read and were put aside")
        default: break
        }
        menu.addItem(.separator())
    }

    func menuDidClose(_ menu: NSMenu) {
        timing = []
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        (item?.view as? TimingRow)?.takeKeys()
        for row in timing { row.needsDisplay = true }
    }

    /// Moves the lyrics, and stays open for it. One row for the song, one for the headphones or speakers.
    private func addTiming(to menu: NSMenu) {
        timing = []
        if engine.found != nil {
            timing.append(TimingRow(read: { [engine] in .init(name: "This song", seconds: engine.found?.shift, limit: TimingStep.farthestInSong) },
                                    move: { [engine] in engine.moveLyricsInSong(by: $0) }, reset: { [engine] in engine.resetShift() }, step: step))
        }
        if engine.output != nil {
            timing.append(TimingRow(read: { [engine] in
                .init(name: engine.output?.name ?? "No sound output", seconds: engine.output == nil ? nil : engine.delay, limit: TimingStep.farthestOnOutput)
            }, move: { [engine] in engine.moveLyrics(by: $0) }, reset: { [engine] in engine.resetDelay() }, step: step))
        }
        guard !timing.isEmpty else { return }
        menu.addItem(.sectionHeader(title: "Move the Lyrics (Option: Small Steps)"))
        for row in timing {
            let item = add(to: menu, "Timing: \(row.content.name)")
            item.isEnabled = true
            item.view = row
        }
        menu.addItem(.separator())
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
        if engine.found?.isUsersChoice == true { add(to: menu, "Back to the App's Choice", #selector(ownChoice)) }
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
    @objc private func wrongLyrics() { engine.showOtherLyrics() }
    @objc private func hideSong() { engine.hideLyricsForSong() }
    @objc private func ownChoice() { engine.useOwnChoice() }
    @objc private func settings() { openSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}
