import AppKit
import LyricsCore
import Testing

/// One row of the menu, without a menu.
struct TimingRowTests {
    /// What the row reads and changes.
    private final class Setting {
        var content: TimingRow.Content
        var step = TimingStep.normal
        init(_ seconds: Double?, limit: Double = 1) { content = .init(name: "This song", seconds: seconds, limit: limit) }
    }

    private func row(_ setting: Setting) -> TimingRow {
        TimingRow(read: { setting.content },
                  move: { setting.content.seconds = TimingStep.move(setting.content.seconds!, by: $0, upTo: setting.content.limit) },
                  reset: { setting.content.seconds = 0 }, step: { setting.step })
    }

    private func texts(_ view: NSView) -> [String] {
        ((view as? NSTextField).map { [$0.stringValue] } ?? []) + view.subviews.flatMap(texts)
    }

    @Test func theButtonsMoveTheLyricsAndTheValueFollows() {
        let setting = Setting(0), row = row(setting)
        #expect(texts(row) == ["This song", "no shift"])
        row.later.performClick(nil)
        row.update()
        #expect(setting.content.seconds == 0.25 && texts(row) == ["This song", delayText(0.25)])
        setting.step = TimingStep.fine
        row.later.performClick(nil)
        row.earlier.performClick(nil)
        row.earlier.performClick(nil)
        row.update()
        #expect(setting.content.seconds == 0.2 && texts(row) == ["This song", delayText(0.20)])
        row.back.performClick(nil)
        row.update()
        #expect(setting.content.seconds == 0 && texts(row) == ["This song", "no shift"])
    }

    /// A button that cannot do anything has to look like it.
    @Test func buttonsAreOffWhereTheyWouldDoNothing() {
        let setting = Setting(0), row = row(setting)
        func works() -> [Bool] {
            row.update()
            return [row.earlier, row.later, row.back].map(\.isEnabled)
        }
        #expect(works() == [true, true, false])
        setting.content.seconds = 1
        #expect(works() == [true, false, true])
        setting.content.seconds = -1
        #expect(works() == [false, true, true])
        setting.content.seconds = nil
        #expect(works() == [false, false, false])
        #expect(texts(row) == ["This song", "no lyrics"])
    }

    @Test func aHeldButtonRepeats() {
        let row = row(Setting(0))
        for button in [row.earlier, row.later] {
            var (delay, interval) = (Float(0), Float(0))
            button.getPeriodicDelay(&delay, interval: &interval)
            #expect(button.isContinuous && delay == 0.4 && interval == 0.15)
        }
        #expect(!row.back.isContinuous)
    }

    @Test func theKeyboardDoesTheSame() {
        let setting = Setting(0), row = row(setting)
        func press(_ key: UInt16, _ characters: String = "") -> Double? {
            row.press(key, characters)
            row.update()
            return setting.content.seconds
        }
        #expect(press(124) == 0.25)
        #expect(press(124) == 0.5)
        #expect(press(123) == 0.25)
        #expect(press(125) == 0.25 && press(36, "\r") == 0.25)
        #expect(press(29, "0") == 0)
        setting.content.seconds = 1
        row.update()
        #expect(press(124) == 1)
    }

    /// Otherwise the menu would open with this row highlighted.
    @Test func aRowTakesTheKeysOnlyWhenTheMenuAsks() {
        let row = row(Setting(0))
        #expect(!row.acceptsFirstResponder)
        row.takeKeys()
        #expect(row.acceptsFirstResponder)
    }

    @Test func voiceOverSeesOneControlThatGoesUpAndDown() {
        let setting = Setting(0), row = row(setting)
        #expect(row.isAccessibilityElement() && row.accessibilityRole() == .incrementor)
        #expect(row.accessibilityLabel() == "Timing of the lyrics, This song")
        #expect(row.accessibilityPerformIncrement())
        row.update()
        #expect(row.accessibilityValue() as? String == delayText(0.25))
        #expect(row.accessibilityPerformDecrement() && row.accessibilityPerformDecrement())
        row.update()
        #expect(row.accessibilityValue() as? String == delayText(-0.25))
        setting.content.seconds = 1
        row.update()
        #expect(!row.accessibilityPerformIncrement())
        #expect(row.later.accessibilityLabel() == "Lyrics later, This song")
        setting.content.seconds = nil
        row.update()
        #expect(!row.isAccessibilityEnabled() && !row.accessibilityPerformDecrement())
    }
}

/// Earlier and Later with the whole engine and its menu, by the real clock. One after the other, because settings are shared.
@Suite(.serialized) struct TimingTests {
    private let stage: Stage
    private let canvas: Canvas
    private let menu: StatusMenu
    private let list = NSMenu()

    init() {
        UserDefaults.standard.removeObject(forKey: "highlightsWords")
        UserDefaults.standard.removeObject(forKey: "delays")
        stage = Stage(withWords: true)
        canvas = Canvas(stage.engine.view)
        menu = StatusMenu(engine: stage.engine)
        menu.step = { TimingStep.normal }
    }

    private var engine: Engine { stage.engine }

    private func rows() -> [TimingRow] {
        menu.menuNeedsUpdate(list)
        return list.items.compactMap { $0.view as? TimingRow }
    }

    private func open(highlights: Bool) async -> Bool {
        engine.setHighlightsWords(highlights)
        guard await stage.open() else { return false }
        return await stage.until(3) { engine.output != nil }
    }

    /// Waits until the song is this far into one of its lines, which are 2 s long.
    private func wait(for part: ClosedRange<Double>) async -> Bool {
        await stage.until(5) { part.contains(stage.spotify.position.truncatingRemainder(dividingBy: 2)) }
    }

    private var moved: Double { (engine.found?.shift ?? 0) + engine.delay }

    /// How many words should be lit right now, give or take 10 ms.
    private func isLitRight() -> Bool {
        guard let meter = LightMeter(engine.view), let phrase = engine.display.cue?.current else { return false }
        let now = Engine.now
        let right = [-0.01, 0.01].map { Highlight(phrase.words, time: .standing(at: stage.spotify.position + $0 - moved), from: now).lit(at: now) }
        return meter.lit(at: now) >= right[0] - 0.02 && meter.lit(at: now) <= right[1] + 0.02
    }

    private func isLineRight() -> Bool {
        guard case .found(let schedule) = engine.state.lyrics, let cue = engine.view.picture.cue else { return false }
        return [-0.06, 0, 0.06].contains { schedule.cue(at: stage.spotify.position - moved + $0) == cue }
    }

    /// The words are due at 0, 0.45 and 0.9 s of each line, and light up in 0.18 s.
    @Test(arguments: [0, 1]) func laterTakesLitWordsBackAndEarlierLightsMore(row index: Int) async throws {
        #expect(await open(highlights: true))
        let row = try #require(rows().count == 2 ? list.items.compactMap { $0.view as? TimingRow }[index] : nil)
        #expect(await wait(for: 0.64...0.67))
        #expect(LightMeter(engine.view)?.lit(at: Engine.now) == 2)
        // In the same moment, not at the next reading.
        row.later.performClick(nil)
        #expect(LightMeter(engine.view)?.lit(at: Engine.now) == 1)
        #expect(isLitRight() && moved == 0.25)
        row.earlier.performClick(nil)
        #expect(isLitRight() && moved == 0)
        row.earlier.performClick(nil)
        row.earlier.performClick(nil)
        #expect(moved == -0.5)
        #expect(LightMeter(engine.view)?.lit(at: Engine.now) == 3)
        #expect(await stage.always(for: 0.5) { isLitRight() })
    }

    /// A reading that differs this little would move the light gently, and never back.
    @Test func aSmallStepIsExactToo() async throws {
        menu.step = { TimingStep.fine }
        #expect(await open(highlights: true))
        let row = try #require(rows().first)
        // The second word is fading in.
        #expect(await wait(for: 0.52...0.55))
        let before = try #require(LightMeter(engine.view)).lit(at: Engine.now)
        row.later.performClick(nil)
        #expect(isLitRight() && moved == 0.05)
        let after = try #require(LightMeter(engine.view)).lit(at: Engine.now)
        #expect(after < before - 0.1)
        row.earlier.performClick(nil)
        row.earlier.performClick(nil)
        #expect(isLitRight() && moved == -0.05)
    }

    @Test(arguments: [true, false]) func aPressCrossesFromLineToLine(highlights: Bool) async throws {
        #expect(await open(highlights: highlights))
        let row = try #require(rows().first)
        // A line appears 0.15 s before it is sung.
        #expect(await wait(for: 0.02...0.05))
        let index = try #require(engine.view.picture.cue?.index)
        row.later.performClick(nil)
        #expect(engine.view.picture.cue?.index == index - 1 && isLineRight())
        // It comes back when it is due.
        #expect(await stage.until(0.4) { engine.view.picture.cue?.index == index })
        #expect(await wait(for: 1.7...1.73))
        let next = try #require(engine.view.picture.cue?.index) + 1
        row.earlier.performClick(nil)
        row.earlier.performClick(nil)
        #expect(engine.view.picture.cue?.index == next && isLineRight())
        #expect((LightMeter(engine.view) != nil) == highlights)
        #expect(await stage.always(for: 2.2) { isLineRight() })
    }

    @Test(arguments: [0, 1]) func aPressWhilePausedShowsTheLyricsAndMovesThem(row index: Int) async throws {
        #expect(await open(highlights: true))
        let rows = rows()
        try #require(rows.count == 2)
        let row = rows[index]
        #expect(await wait(for: 0.64...0.67))
        stage.spotify.pause()
        #expect(await stage.until(5) { engine.display.reason == .paused })
        row.later.performClick(nil)
        #expect(engine.display.isOpen && isLitRight())
        row.earlier.performClick(nil)
        #expect(isLitRight() && moved == 0)
        #expect(await stage.always(for: 1.8) { engine.display.isOpen })
        #expect(await stage.until(0.6) { engine.display.reason == .paused })
    }

    @Test func theLimitsAndTheWayBack() async throws {
        #expect(await open(highlights: false))
        let rows = rows()
        for _ in 0..<6 { rows[1].later.performClick(nil) }
        #expect(engine.delay == 1 && !rows[1].later.isEnabled && rows[1].earlier.isEnabled)
        rows[1].back.performClick(nil)
        #expect(engine.delay == 0 && rows[1].later.isEnabled && !rows[1].back.isEnabled)
        for _ in 0..<130 { rows[0].earlier.performClick(nil) }
        #expect(engine.found?.shift == -30 && !rows[0].earlier.isEnabled)
        rows[0].back.performClick(nil)
        #expect(engine.found?.shift == 0 && engine.view.picture.cue != nil && isLineRight())
    }

    /// Many presses in a row are saved one after the other, so the last one counts.
    @Test func whatWasPressedIsSaved() async throws {
        #expect(await open(highlights: false))
        let row = try #require(rows().first), id = try #require(engine.found?.version.fingerprint)
        for _ in 0..<9 { row.later.performClick(nil) }
        for _ in 0..<2 { row.earlier.performClick(nil) }
        func saved() -> Double? {
            guard let data = try? Data(contentsOf: stage.folder.appending(path: "corrections.json")),
                  let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let song = (all["songs"] as? [String: Any])?["spotify:track:a"] as? [String: Any] else { return nil }
            return (song["shifts"] as? [String: Double])?[id]
        }
        #expect(await stage.until(2) { saved() == 1.75 })
        #expect(await stage.always(for: 0.2) { saved() == 1.75 })
    }

    @Test func theOpenMenuFollowsTheSong() async throws {
        #expect(await open(highlights: false))
        let row = try #require(rows().first)
        row.later.performClick(nil)
        #expect(row.content.seconds == 0.25)
        stage.spotify.play("spotify:track:b", from: 0.7)
        #expect(await stage.until(1.5) { row.content.seconds == nil && !row.later.isEnabled })
        #expect(await stage.until(4) { row.content.seconds == 0 && row.later.isEnabled })
        // Once it is closed, nobody works for it any more.
        menu.menuDidClose(list)
        engine.moveLyricsInSong(by: TimingStep.normal)
        #expect(engine.found?.shift == 0.25 && row.content.seconds == 0)
    }

    @Test func theMenuHasARowForEachAndNoneWithoutLyrics() async throws {
        #expect(rows().isEmpty)
        #expect(await open(highlights: false))
        let output = try #require(engine.output?.name)
        #expect(rows().map(\.content.name) == ["This song", output])
        #expect(rows().map(\.content.limit) == [30, 1])
        #expect(!list.items.contains { $0.view != nil && !$0.isEnabled })
        #expect(!list.items.contains { $0.title.hasPrefix("Lyrics Earlier") || $0.title.hasPrefix("Lyrics Later") })
    }
}
