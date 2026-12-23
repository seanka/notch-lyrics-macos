import AppKit
import LyricsCore
import Testing

private func track(_ title: String, _ artist: String = "Paper Boat") -> Track {
    Track(id: "spotify:track:a", title: title, artist: artist, album: "", durationMS: 0)
}

/// The line itself: what is in it, and what happens if it is too long.
struct SongTitleTests {
    private nonisolated static let titles = [
        "Quiet Lamp", "Everything We Ever Folded Into Paper Boats, and All the Harbours They Were Meant to Reach", "静かな灯と紙の船と真夜中の灯台と忘れられた手紙の物語と静かな雨の夜",
        "โคมไฟเงียบกับเรือกระดาษที่ริมหน้าต่างในคืนฝนตกที่ไม่มีวันสิ้นสุด", "مصباح هادئ وقارب من ورق ونافذة تنتظر المطر في ليلة طويلة جدا", "מנורה שקטה וסירת נייר וחלון שמחכה לגשם בלילה ארוך מאוד",
        "🪁👨‍👩‍👧‍👦🇮🇩🏳️‍🌈🪁👨‍👩‍👧‍👦🇮🇩🏳️‍🌈🪁👨‍👩‍👧‍👦🇮🇩🏳️‍🌈🪁👨‍👩‍👧‍👦🇮🇩🏳️‍🌈🪁👨‍👩‍👧‍👦🇮🇩🏳️‍🌈", "W", "",
    ]

    /// Without the marks that keep the directions of writing apart.
    private func text(_ line: NSAttributedString) -> String { line.string.filter { !"\u{2068}\u{2069}".contains($0) } }

    private func width(_ line: NSAttributedString) -> CGFloat {
        CTLineGetTypographicBounds(CTLineCreateWithAttributedString(line), nil, nil, nil)
    }

    @Test func titleAndArtistInOneLineWithoutAdditions() throws {
        let title = try #require(SongTitle(track("Quiet Lamp (feat. Tide) - Live - Remastered 2011")))
        #expect(text(title.fitted(to: 400, size: 10, increasesContrast: false)) == "Quiet Lamp - Live  ·  Paper Boat")
    }

    @Test func aMissingArtistOrTitleLeavesNoDotBehind() throws {
        #expect(text(try #require(SongTitle(track("Quiet Lamp", " "))).fitted(to: 400, size: 10, increasesContrast: false)) == "Quiet Lamp")
        #expect(text(try #require(SongTitle(track("", "Paper Boat"))).fitted(to: 400, size: 10, increasesContrast: false)) == "Paper Boat")
        #expect(SongTitle(track("", "")) == nil)
    }

    /// 184 pt is the room under the notch, and the room in the narrowest shelf. 404 is that in the widest.
    @Test(arguments: titles, titles) func whateverIsTooLongEndsInAnEllipsisAndFits(name: String, artist: String) {
        guard let title = SongTitle(track(name, artist)) else { return }
        for size in [10.0, 11] {
            for room in [184.0, 260, 404] {
                let line = title.fitted(to: room, size: size, increasesContrast: false)
                let parts = text(line).components(separatedBy: "  ·  ")
                #expect(width(line) <= room)
                #expect(parts.count == (name.isEmpty || artist.isEmpty ? 1 : 2))
                // Only what does not fit is cut, and never in the middle of a character.
                #expect(text(line).contains("…") == (title.width(size: size) > room))
                for (part, whole) in zip(parts, [name, artist].filter { !$0.isEmpty }) where part.hasSuffix("…") {
                    let start = Array(part.dropLast())
                    #expect(!start.isEmpty && Array(whole).starts(with: start))
                }
            }
        }
    }

    @Test func aShortTitleLeavesItsRoomToTheArtistAndTheOtherWayRound() throws {
        let long = Self.titles[1]
        let artist = try #require(SongTitle(track("W", long))).fitted(to: 300, size: 10, increasesContrast: false)
        #expect(text(artist).hasPrefix("W  ·  Everything") && width(artist) > 280)
        let title = try #require(SongTitle(track(long, "W"))).fitted(to: 300, size: 10, increasesContrast: false)
        #expect(text(title).hasSuffix("…  ·  W") && width(title) > 280)
    }

    /// Two names written from right to left would otherwise change places.
    @Test(arguments: ["Quiet Lamp", "מנורה שקטה", "مصباح هادئ (Live)"], ["Paper Boat", "סירת נייר", "قارب ورقي"])
    func theTitleIsAlwaysLeftOfTheArtist(name: String, artist: String) throws {
        let line = try #require(SongTitle(track(name, artist))).fitted(to: 400, size: 10, increasesContrast: false)
        let dot = (line.string as NSString).range(of: "·").location
        var places: [(index: CFIndex, x: CGFloat)] = []
        for run in CTLineGetGlyphRuns(CTLineCreateWithAttributedString(line)) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            var indices = [CFIndex](repeating: 0, count: count), positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetStringIndices(run, CFRange(), &indices)
            CTRunGetPositions(run, CFRange(), &positions)
            places += zip(indices, positions).map { ($0, $1.x) }
        }
        let middle = try #require(places.first { $0.index == dot }).x
        #expect(places.allSatisfy { $0.index < dot - 2 ? $0.x < middle : $0.index > dot + 2 ? $0.x > middle : true })
    }

    /// The contrast of white with this opacity on black, by the formula of the WCAG.
    private func contrast(_ opacity: CGFloat) -> Double { (pow((opacity + 0.055) / 1.055, 2.4) + 0.05) / 0.05 }

    @Test func easyToReadButQuieterThanTheLyrics() {
        #expect([IslandLayout.titleWhite, IslandLayout.artistWhite].allSatisfy { contrast($0) >= 4.5 })
        #expect([IslandLayout.titleWhiteInContrast, IslandLayout.artistWhiteInContrast].allSatisfy { contrast($0) >= 7 })
        #expect(max(IslandLayout.titleWhite, IslandLayout.artistWhite) <= CGFloat(IslandLayout.nextOpacity))
        #expect(max(IslandLayout.titleWhiteInContrast, IslandLayout.artistWhiteInContrast) <= CGFloat(IslandLayout.nextOpacityInContrast))
        for size in Preferences.TextSize.allCases {
            var layout = Stage.layout
            layout.textSize = size.points
            #expect(layout.titleSize >= 10 && layout.titleSize < layout.textSize * IslandLayout.nextScale)
        }
    }
}

/// The title on the shelf, without the engine.
struct TitleRowTests {
    private nonisolated static let long = "Everything We Ever Folded Into Paper Boats, and All the Harbours"

    /// Two lines, a long break, and two more.
    private static func cues(textSize: CGFloat = 14) -> [LineSchedule.Cue] {
        let lines = [2, 4, 40, 42].enumerated().map { LyricLine(startMS: $1 * 1000, text: "paper boat \($0)") }
        return LineSchedule(SyncedLyrics(timing: .lines, lines: lines), splitter: PhraseSplitter(maxWidth: 404) { LineText.width($0, size: textSize) }).cues
    }

    private static func layout(_ textSize: CGFloat = 14, showsTitle: Bool = true) -> IslandLayout {
        var layout = Stage.layout
        (layout.textSize, layout.showsTitle) = (textSize, showsTitle)
        return layout
    }

    private func picture(_ cue: LineSchedule.Cue?, _ title: String? = "Quiet Lamp", song: String = "a", width: CGFloat = 320) -> IslandView.Picture {
        .init(trackID: song, cue: cue, width: width, title: title.flatMap { SongTitle(track($0)) })
    }

    private func all(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(all) }
    private func shelf(_ view: IslandView) -> CAShapeLayer { view.layer!.sublayers![0].sublayers![0] as! CAShapeLayer }
    private func moving(_ layer: CALayer) -> Set<String> { all(layer).reduce(into: []) { $0.formUnion($1.animationKeys() ?? []) } }
    private func shown(_ view: IslandView) -> [CALayer] { view.titleRow?.all.filter { $0.opacity == 1 } ?? [] }

    private let cues = Self.cues()
    private var first: LineSchedule.Cue { cues.first { $0.index == 0 }! }
    private var second: LineSchedule.Cue { cues.first { $0.index == 1 }! }
    private var pause: LineSchedule.Cue { cues.first { $0.index == 1 && !$0.isOpen }! }

    // MARK: Off

    @Test(arguments: [(14.0, 48.0), (16, 54), (18, 60)]) func withoutTheTitleTheShelfIsAsBefore(textSize: CGFloat, height: CGFloat) {
        let layout = Self.layout(textSize, showsTitle: false), view = IslandView(layout: layout)
        #expect(layout.shelfHeight == height)
        #expect(layout.currentRow == 38 + 5 + layout.rowHeight / 2)
        for cue in Self.cues(textSize: textSize) {
            view.show(picture(cue, nil), at: CACurrentMediaTime())
            #expect(view.layer!.sublayers![0].sublayers!.count == 2 && view.titleRow == nil)
            #expect(view.size == ShelfSize(width: cue.isOpen ? 320 : 220, drop: cue.isOpen ? height : 0))
        }
    }

    // MARK: On

    @Test(arguments: [(14.0, 59.0, 20.0), (16, 65, 20), (18, 72, 22)]) func theShelfIsALittleHigherAndNoWider(textSize: CGFloat, height: CGFloat, resting: CGFloat) {
        let layout = Self.layout(textSize)
        #expect(layout.shelfHeight == height)
        #expect(layout.restingSize == ShelfSize(width: 220, drop: resting))
        #expect(layout.shelfWidth(forLine: 250) == Self.layout(textSize, showsTitle: false).shelfWidth(forLine: 250))
        // The window has the same size at all times, and room for the spring.
        #expect(layout.windowFrame == Self.layout(14, showsTitle: false).windowFrame)
        #expect(layout.windowFrame.contains(layout.shelfFrame(ShelfSize(width: 440, drop: height + IslandLayout.margin))))
        #expect(layout.shelfFrame(layout.restingSize) == CGRect(x: 790, y: 1169 - 38 - resting, width: 220, height: resting))
    }

    @Test(arguments: ["Quiet Lamp", long]) func itIsDrawnOncePerSongAndStaysWhereItIs(title: String) throws {
        let view = IslandView(layout: Self.layout())
        view.show(picture(cues[0], title), at: CACurrentMediaTime())
        let layers = try #require(view.titleRow).all
        // The whole title fits under the notch, or there is a shorter version for that place.
        #expect(layers.count == (title == Self.long ? 2 : 1))
        let images = layers.map { ObjectIdentifier($0.contents as AnyObject) }
        for cue in cues {
            view.show(picture(cue, title), at: CACurrentMediaTime())
            let now = view.titleRow!.all
            #expect(zip(now, layers).allSatisfy { $0 === $1 } && now.map { ObjectIdentifier($0.contents as AnyObject) } == images)
            #expect(now.allSatisfy { $0.position == CGPoint(x: view.bounds.midX, y: 38 + 10) })
            #expect(now.allSatisfy { Set($0.animationKeys() ?? []).isSubset(of: ["opacity"]) })
            // One of them, and only one, whether the shelf is open or not.
            #expect(shown(view).count == 1)
            #expect(shown(view)[0].bounds.width <= view.size.width - 2 * IslandLayout.textPadding + 5)
        }
    }

    @Test func aShortTitleDoesNotEvenBlinkWhenTheShelfShrinksOrGrows() throws {
        let view = IslandView(layout: Self.layout())
        view.show(picture(first), at: CACurrentMediaTime())
        view.titleRow!.open.removeAllAnimations()
        for cue in cues.drop(while: { $0 != second }) {
            view.show(picture(cue), at: CACurrentMediaTime())
            #expect(view.titleRow!.open.animationKeys() == nil && view.titleRow!.open.opacity == 1)
        }
    }

    @Test(arguments: [false, true]) func inABreakOnlyTheTitleIsLeftUnderTheNotch(reducesMotion: Bool) {
        let layout = Self.layout(), view = IslandView(layout: layout, options: DisplayOptions(reducesMotion: reducesMotion))
        view.show(picture(first), at: CACurrentMediaTime())
        view.show(picture(second), at: CACurrentMediaTime())
        view.show(picture(pause), at: CACurrentMediaTime())
        #expect(view.picture.extent == .resting && view.size == layout.restingSize)
        #expect(shown(view).count == 1)
        #expect(view.layer!.sublayers![0].sublayers![1].opacity == 0)
        // What is black: the shelf itself, or the one behind it that stays when the shelf fades away.
        let black = all(view.layer!).compactMap { $0 as? CAShapeLayer }.filter { $0.opacity == 1 }
        #expect(black.map { $0.path!.boundingBox.size } == [CGSize(width: 220, height: 38 + 20)])

        view.show(picture(cues.last { $0.isOpen }!), at: CACurrentMediaTime())
        #expect(view.size == ShelfSize(width: 320, drop: layout.shelfHeight))
        #expect(shelf(view).opacity == 1 && shelf(view).path!.boundingBox.height == 38 + layout.shelfHeight)
        #expect(view.layer!.sublayers![0].sublayers![1].opacity == 1)
    }

    @Test(arguments: ["Quiet Lamp", long]) func withReduceMotionEverythingOnlyFades(title: String) {
        let view = IslandView(layout: Self.layout(), options: DisplayOptions(reducesMotion: true))
        for cue in cues {
            view.show(picture(cue, title), at: CACurrentMediaTime())
            #expect(moving(view.layer!).isSubset(of: ["opacity"]))
        }
    }

    // MARK: Another song

    @Test(arguments: [false, true]) func notOneFrameOfTheOldTitle(reducesMotion: Bool) throws {
        for next in [picture(nil, nil, song: "b"), picture(cues[0], "Slow Tide", song: "b"), picture(first, "Slow Tide", song: "b")] {
            for before in [first, pause] {
                let view = IslandView(layout: Self.layout(), options: DisplayOptions(reducesMotion: reducesMotion))
                view.show(picture(before, Self.long), at: CACurrentMediaTime())
                let old = try #require(view.titleRow).all
                view.show(next, at: CACurrentMediaTime() + 0.05)
                let left = all(view.layer!)
                #expect(old.allSatisfy { layer in !left.contains { $0 === layer } })
                #expect(view.titleRow?.title == next.title)
            }
        }
    }

    @Test func aTitleThatIsNotWantedAnyMoreIsGone() {
        let view = IslandView(layout: Self.layout())
        view.show(picture(first), at: CACurrentMediaTime())
        view.change(layout: Self.layout(showsTitle: false), options: DisplayOptions())
        #expect(view.titleRow == nil && view.layer!.sublayers![0].sublayers!.count == 2)
    }
}

/// The switch and the whole engine, by the real clock. One after the other, because the setting is shared.
@Suite(.serialized) final class TitleSettingTests {
    private let stage: Stage
    private let canvas: Canvas

    init() {
        UserDefaults.standard.removeObject(forKey: "showsTitle")
        stage = Stage()
        canvas = Canvas(stage.engine.view)
        stage.spotify.name(Stage.songWithBreak, for: "spotify:track:tide")
        stage.spotify.name(Stage.songWithoutLyrics, for: "spotify:track:empty")
        stage.spotify.name("Second Lamp (feat. Tide)", for: "spotify:track:b")
        stage.spotify.name("Third Lamp", for: "spotify:track:c")
    }

    isolated deinit { UserDefaults.standard.removeObject(forKey: "showsTitle") }

    private var view: IslandView { stage.engine.view }
    private var shownTitle: String? { view.titleRow?.title.title }

    private func openTheBreak(at position: Double = 30) async -> Bool {
        stage.spotify.play("spotify:track:tide", from: position)
        stage.engine.start()
        return await stage.until(5) { view.picture.extent == .resting }
    }

    @Test func offUntilTheUserTurnsItOn() async {
        let menu = StatusMenu(engine: stage.engine)
        func item() -> NSMenuItem? {
            let list = NSMenu()
            menu.menuNeedsUpdate(list)
            return list.items.first { $0.title == "Show Song Title" }
        }
        #expect(item()?.state == .off)
        #expect(await stage.open())
        #expect(view.titleRow == nil && view.picture.title == nil && view.size.drop == 48)

        let phrases = stage.engine.state.lyrics, width = view.picture.width
        let choice = item()
        _ = choice?.target?.perform(choice!.action!, with: choice)
        #expect(item()?.state == .on && Preferences.showsTitle)
        #expect(shownTitle == "Quiet Lamp" && view.titleRow?.title.artist == "Lamp" && view.size.drop == 59)
        // The same phrases in the same width.
        #expect(stage.engine.state.lyrics == phrases && view.picture.width == width)
        #expect(await stage.always(for: 1) { stage.isRight() })

        stage.engine.setShowsTitle(false)
        #expect(view.titleRow == nil && view.size.drop == 48 && !Preferences.showsTitle)
    }

    @Test func itFollowsTheTextSizeAndANewScreen() async {
        defer { stage.engine.setTextSize(.small) }
        stage.engine.setShowsTitle(true)
        #expect(await stage.open())
        stage.engine.setTextSize(.large)
        #expect(view.size.drop == 72 && shownTitle == "Quiet Lamp")
        stage.layout?.centre = 640
        stage.centers.app.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        #expect(view.island.centre == 640 && view.size.drop == 72 && shownTitle == "Quiet Lamp")
    }

    @Test func inABreakTheTitleStaysAndNothingElse() async {
        stage.engine.setShowsTitle(true)
        #expect(await openTheBreak())
        #expect(shownTitle == Stage.songWithBreak && view.size == view.island.restingSize)
        #expect(stage.engine.display.reason == nil && stage.isHidden)
        #expect(await stage.always(for: 1) { view.picture.extent == .resting })
        stage.spotify.play("spotify:track:tide", from: 58.8)
        #expect(await stage.until(2.5) { view.picture.extent == .open(width: view.picture.width) })
        #expect(shownTitle == Stage.songWithBreak)
    }

    @Test func beforeTheFirstLineToo() async {
        stage.engine.setShowsTitle(true)
        #expect(await openTheBreak(at: 2))
        #expect(shownTitle == Stage.songWithBreak)
    }

    /// As before, if the switch is off.
    @Test func withoutTheSwitchABreakClosesTheShelf() async {
        stage.spotify.play("spotify:track:tide", from: 30)
        stage.engine.start()
        #expect(await stage.until(5) { stage.engine.display.cue != nil })
        #expect(await stage.always(for: 0.5) { view.picture.extent == .closed && view.titleRow == nil })
    }

    @Test func aPauseInABreakClosesTheShelfAfterTwoSeconds() async {
        stage.engine.setShowsTitle(true)
        #expect(await openTheBreak())
        stage.spotify.pause()
        #expect(await stage.until(4) { view.picture.extent == .closed })
        #expect(stage.engine.display.reason == .paused && view.titleRow?.all.allSatisfy { $0.opacity == 0 } != false)
        stage.spotify.play("spotify:track:tide", from: 31)
        #expect(await stage.until(2) { view.picture.extent == .resting })
    }

    @Test func hidingTheLyricsHidesTheTitle() async {
        stage.engine.setShowsTitle(true)
        #expect(await openTheBreak())
        stage.engine.toggleHidden()
        #expect(view.picture.extent == .closed && view.size.drop == 0)
        stage.engine.toggleHidden()
        #expect(view.picture.extent == .resting)
        stage.announceEverywhere("com.apple.screenIsLocked")
        #expect(view.picture.extent == .closed)
    }

    @Test func aSongWithoutLyricsShowsNothing() async {
        stage.engine.setShowsTitle(true)
        #expect(await stage.open())
        stage.spotify.play("spotify:track:empty", from: 5)
        #expect(await stage.until(2) { stage.engine.state.trackID == "spotify:track:empty" })
        #expect(view.titleRow == nil)
        #expect(await stage.until(4) { stage.engine.state.lyrics == .notFound })
        #expect(await stage.always(for: 0.5) { view.picture.extent == .closed && view.titleRow == nil })
    }

    /// Looked at every 5 ms: the title belongs to the song that plays, and to the lyrics that are there.
    @Test func throughEverySongChangeTitleAndLyricsBelongTogether() async {
        let titles = ["spotify:track:a": "Quiet Lamp", "spotify:track:b": "Second Lamp", "spotify:track:c": "Third Lamp", "spotify:track:tide": Stage.songWithBreak]
        stage.engine.setShowsTitle(true)
        #expect(await stage.open())
        var seen: Set<String> = []
        func fits() -> Bool {
            guard let shown = view.titleRow?.title else { return view.picture.title == nil }
            seen.insert(shown.title)
            guard let song = stage.engine.state.trackID, case .found = stage.engine.state.lyrics else { return false }
            return shown.title == titles[song] && stage.engine.found?.track.id == song && view.picture.trackID == song
        }
        // The second time round, the lyrics are saved and there at once.
        for song in ["b", "tide", "c", "a", "b", "tide", "c"] {
            stage.spotify.play("spotify:track:\(song)", from: 21)
            #expect(await stage.always(for: 1.2) { fits() })
            #expect(await stage.until(3) { fits() && shownTitle == titles["spotify:track:\(song)"] })
        }
        #expect(seen == Set(titles.values))
    }

    @Test func theEventLogHasNoTitles() async throws {
        stage.engine.setShowsTitle(true)
        #expect(await stage.open())
        stage.spotify.play("spotify:track:b", from: 21)
        #expect(await stage.until(5) { shownTitle == "Second Lamp" })
        stage.engine.log.write(waits: true)
        let files = LogFiles.own(in: stage.folder.appending(path: "logs"))
        let text = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined()
        #expect(text.contains("song title"))
        #expect(!text.contains("Lamp") && !text.contains("Boats") && !text.contains("Tide"))
    }
}
