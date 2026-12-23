import AppKit
import LyricsLibrary
import Testing

struct StatusMenuTests {
    private func titles(_ stage: Stage) -> [String] {
        let list = NSMenu()
        list.autoenablesItems = false
        StatusMenu(engine: stage.engine).menuNeedsUpdate(list)
        return list.items.filter { !$0.isSeparatorItem }.map(\.title)
    }

    @Test func theMenuHoldsOnlyWhatOneNeedsWhileASongPlays() async {
        let stage = Stage()
        #expect(await stage.open())
        // A Mac without any sound output has no row for it.
        let shown = titles(stage).filter { !$0.hasPrefix("Timing: ") || $0 == "Timing: This song" }
        #expect(shown == ["Showing lyrics", "Hide Lyrics", "Wrong Lyrics", "Move the Lyrics (Option: Small Steps)", "Timing: This song",
                          "Settings…", "Quit Notch Lyrics"])
    }

    @Test func whileItIsOffTheMenuSaysHowToTurnItOn() async {
        let stage = Stage(drawsAtNotch: false)
        #expect(titles(stage) == ["Off. Turn on in Settings.", "Settings…", "Quit Notch Lyrics"])
    }

    @Test func correctionsThatCannotBeSavedAreMentioned() async throws {
        let stage = Stage()
        #expect(await stage.open())
        let folder = stage.folder.path(percentEncoded: false), notice = "Your corrections cannot be saved right now"
        #expect(!titles(stage).contains(notice))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        stage.engine.moveLyricsInSong(by: 0.25)
        #expect(await stage.until(2) { titles(stage).contains(notice) })
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
        stage.engine.moveLyricsInSong(by: 0.25)
        #expect(await stage.until(2) { !titles(stage).contains(notice) })
    }
}

struct ShortcutTests {
    private func shortcut(_ characters: String, _ flags: NSEvent.ModifierFlags) -> Shortcut? {
        Shortcut(event: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                                         characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 8)!)
    }

    @Test(arguments: [("l", "⌃L"), (" ", "⌃Space"), ("\u{F704}", "⌃F1"), ("\u{F708}", "⌃F5"), ("\u{F70F}", "⌃F12"), ("\u{F700}", "⌃↑"), ("\u{F703}", "⌃→"), ("\u{F72D}", "⌃⇟")])
    func everyKeyHasANameThatCanBeRead(characters: String, label: String) {
        #expect(shortcut(characters, .control)?.label == label)
    }

    /// Otherwise nothing could be copied any more, in any app.
    @Test func commandAloneBelongsToTheApps() {
        #expect(shortcut("c", .command) == nil && shortcut("c", [.command, .shift]) == nil && shortcut("c", []) == nil)
        #expect(shortcut("c", [.command, .option])?.label == "⌥⌘C")
    }

    /// Such as one that was chosen before version 0.8.
    @Test func aSavedShortcutIsNotQuestioned() throws {
        let saved = Data(#"{"key":"l","keyCode":37,"modifiers":1048576}"#.utf8)
        #expect(try JSONDecoder().decode(Shortcut.self, from: saved).label == "⌘L")
    }
}
