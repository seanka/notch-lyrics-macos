import AppKit
import LyricsCore
import Metal
import Testing

/// Reads the light on the words from what Core Animation was given, at any moment.
struct LightMeter {
    let mask: CAGradientLayer

    /// The current line, if its words light up.
    init?(_ view: IslandView) {
        let text = view.layer!.sublayers![0].sublayers![1]
        let lines = (text.sublayers ?? []).filter { $0.position.y == view.island.currentRow && $0.opacity > 0 }
        guard let mask = lines.last?.mask as? CAGradientLayer else { return nil }
        self.mask = mask
    }

    private func alphas(_ colors: Any?) -> [Double] { (colors as! [CGColor]).map { Double($0.alpha) } }

    /// From 0 to 1 for every stretch of the line, from left to right.
    func light(at time: Double) -> [Double] {
        var values = alphas(mask.colors)
        if let animation = mask.animation(forKey: "colors") as? CAKeyframeAnimation {
            let part = (time - animation.beginTime) / animation.duration
            let steps = zip(animation.keyTimes!.map(\.doubleValue), animation.values!.map(alphas)).map { (at: $0, values: $1) }
            if let next = steps.firstIndex(where: { $0.at > part }) {
                let (from, to) = (steps[max(next - 1, 0)], steps[next])
                let share = to.at > from.at ? max(part - from.at, 0) / (to.at - from.at) : 0
                values = zip(from.values, to.values).map { $0 + ($1 - $0) * share }
            }
        }
        // Both ends of a stretch are always equally bright.
        return stride(from: 0, to: values.count, by: 2).map { values[$0] }
    }

    /// The light of the whole line in words, for lines in which every word is one stretch.
    func lit(at time: Double) -> Double { light(at: time).reduce(0, +) }
}

/// A place to draw without a window. Core Animation forgets the animations of anything that is drawn nowhere.
final class Canvas {
    private let renderer: CARenderer

    init(_ view: IslandView) {
        let size = view.bounds.size, device = MTLCreateSystemDefaultDevice()!
        let form = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(size.width), height: Int(size.height), mipmapped: false)
        form.usage = .renderTarget
        renderer = CARenderer(mtlTexture: device.makeTexture(descriptor: form)!)
        renderer.layer = CALayer()
        renderer.layer!.addSublayer(view.layer!)
        CATransaction.flush()
    }
}

struct WordLightTests {
    private static func schedule(_ timing: SyncedLyrics.Timing = .words, scaledTo width: Double = 1000) -> LineSchedule {
        let lines = [2000, 5000, 8000].map { start in
            LyricLine(startMS: start, text: "paper boats drift \(start)", words: timing == .lines ? [] :
                ["paper ", "boats ", "drift ", "\(start)"].enumerated().map { LyricWord(startMS: start + $0 * 500, text: $1) })
        }
        return LineSchedule(SyncedLyrics(timing: timing, lines: lines), splitter: PhraseSplitter(maxWidth: width) { LineText.width($0, size: 14) })
    }

    /// Shows everything up to `position` as if the song had started at `start`.
    private func view(upTo position: Double, start: Double, lights: Bool = true, schedule: LineSchedule = schedule(), options: DisplayOptions = DisplayOptions()) -> IslandView {
        let view = IslandView(layout: Stage.layout, options: options)
        for cue in schedule.cues where cue.position <= position {
            view.show(.init(trackID: "a", cue: cue, time: lights ? .moving(since: start) : nil, width: 320), at: start + max(cue.position, 0))
        }
        return view
    }

    private func picture(_ view: IslandView, _ time: LyricsTime?) -> IslandView.Picture {
        var picture = view.picture
        picture.time = time
        return picture
    }

    private func all(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(all) + (layer.mask.map(all) ?? []) }

    private let start = CACurrentMediaTime() + 50

    @Test func wordsLightUpOneAfterTheOtherAtTheirTime() throws {
        let meter = try #require(LightMeter(view(upTo: 5, start: start)))
        #expect(meter.light(at: start + 4.9) == [0, 0, 0, 0])
        #expect(meter.light(at: start + 4.999) == [0, 0, 0, 0])
        #expect(abs(meter.light(at: start + 5.09)[0] - 0.5) < 1e-3)
        #expect(meter.light(at: start + 5.4) == [1, 0, 0, 0])
        #expect(meter.light(at: start + 6.4) == [1, 1, 1, 0])
        #expect(meter.light(at: start + 7) == [1, 1, 1, 1])
    }

    /// One animation for all words. The app has nothing to do until the next line.
    @Test func theWholeLineIsHandedOverAtOnce() throws {
        let mask = try #require(LightMeter(view(upTo: 5, start: start))).mask
        #expect(Set(mask.animationKeys() ?? []) == ["colors", "backgroundColor"])
        #expect(mask.sublayers == nil)
        #expect(mask.animation(forKey: "colors")!.preferredFrameRateRange.maximum == 30)
    }

    @Test func theNextLineStaysAsItIs() {
        let view = view(upTo: 5, start: start)
        let masked = all(view.layer!).filter { $0.mask != nil }
        #expect(masked.count { $0.position.y == Stage.layout.currentRow } == 1)
        #expect(!masked.contains { $0.position.y == Stage.layout.nextRow })
    }

    @Test func withTheSwitchOffNothingIsDifferent() {
        let (off, lines) = (view(upTo: 5, start: start, lights: false), view(upTo: 5, start: start, lights: true, schedule: Self.schedule(.lines)))
        for view in [off, lines] {
            #expect(all(view.layer!).allSatisfy { $0.mask == nil && !($0 is CAGradientLayer) })
            #expect(Set(all(view.layer!).flatMap { $0.animationKeys() ?? [] }) == ["path", "opacity", "position.y", "transform.scale"])
        }
    }

    @Test func theSwitchWorksInTheMiddleOfALine() throws {
        let view = view(upTo: 5, start: start, lights: false)
        view.show(picture(view, .moving(since: start)), at: start + 5.7)
        #expect(try #require(LightMeter(view)).light(at: start + 5.7) == [1, 1, 0, 0])
        view.show(picture(view, nil), at: start + 5.8)
        #expect(LightMeter(view) == nil)
        #expect(all(view.layer!).allSatisfy { $0.mask == nil })
    }

    // MARK: When the song does not simply go on

    @Test func aPauseStopsTheLightAndAResumeStartsItAgain() throws {
        let view = view(upTo: 5, start: start)
        view.show(picture(view, .standing(at: 5.7)), at: start + 5.7)
        let meter = try #require(LightMeter(view))
        #expect(meter.mask.animation(forKey: "colors") == nil)
        #expect(meter.light(at: start + 60) == [1, 1, 0, 0])
        view.show(picture(view, .moving(since: start + 54)), at: start + 60)
        #expect(meter.light(at: start + 60.3) == [1, 1, 1, 0])
        #expect(meter.light(at: start + 60.8) == [1, 1, 1, 1])
    }

    @Test func aSeekWithinTheLineMovesTheLightBothWays() throws {
        let view = view(upTo: 5, start: start)
        view.show(picture(view, .moving(since: start + 1)), at: start + 6.4)
        #expect(try #require(LightMeter(view)).light(at: start + 6.4) == [1, 0, 0, 0])
        view.show(picture(view, .moving(since: start)), at: start + 6.45)
        #expect(try #require(LightMeter(view)).light(at: start + 6.45) == [1, 1, 1, 0])
    }

    @Test(arguments: [0.1, -0.1]) func aCorrectionReachesALineThatIsRunning(by step: Double) throws {
        let view = view(upTo: 5, start: start)
        view.show(picture(view, .moving(since: start + step)), at: start + 5.52)
        let meter = try #require(LightMeter(view))
        #expect(abs(meter.light(at: start + 6 + step + 0.09)[2] - 0.5) < 1e-3)
        // What is lit stays lit.
        #expect(meter.light(at: start + 5.52)[1] >= 0.11 && meter.light(at: start + 5.55)[1] >= 0.11)
    }

    @Test func anotherSongLeavesNoLightBehind() {
        let view = view(upTo: 5, start: start)
        view.show(.init(trackID: "b", cue: nil, time: nil, width: 320), at: start + 5.7)
        #expect(all(view.layer!).allSatisfy { $0.mask == nil })
        view.show(.init(trackID: "b", cue: Self.schedule(.lines).cue(at: 2.1), time: nil, width: 320), at: start + 6)
        #expect(LightMeter(view) == nil)
    }

    // MARK: Accessibility

    @Test func withReduceMotionNothingSweepsAcross() throws {
        let view = view(upTo: 5, start: start, options: DisplayOptions(reducesMotion: true))
        #expect(Set(all(view.layer!).flatMap { $0.animationKeys() ?? [] }) == ["opacity", "colors"])
        let meter = try #require(LightMeter(view))
        // The edges of the words never move, and each word is equally bright from its beginning to its end.
        let values = (meter.mask.animation(forKey: "colors") as! CAKeyframeAnimation).values as! [[CGColor]]
        #expect(values.allSatisfy { colors in stride(from: 0, to: colors.count, by: 2).allSatisfy { colors[$0].alpha == colors[$0 + 1].alpha } })
        #expect(meter.light(at: start + 5.4) == [1, 0, 0, 0])
    }

    /// The contrast of white with this opacity on black, by the formula of the WCAG.
    private func contrast(_ opacity: Double) -> Double { (pow((opacity + 0.055) / 1.055, 2.4) + 0.05) / 0.05 }

    @Test func unsungWordsAreEasyToReadAndNotMistakenForTheNextLine() throws {
        for contrasts in [false, true] {
            let mask = try #require(LightMeter(view(upTo: 5, start: start, options: DisplayOptions(increasesContrast: contrasts)))).mask
            let unsung = Double(mask.backgroundColor!.alpha)
            // 7 is the strictest limit that the WCAG has for text.
            #expect(contrast(unsung) >= 7)
            #expect(unsung < 0.9)
            if contrasts { #expect(unsung > Double(IslandLayout.unsungOpacity)) } else { #expect(unsung > Double(IslandLayout.nextOpacity)) }
        }
    }

    // MARK: Where the words are

    private func words(_ texts: [String]) -> (text: String, words: [SungWord]) {
        let line = LyricLine(startMS: 0, text: texts.joined().trimmingCharacters(in: .whitespaces), words: texts.enumerated().map { LyricWord(startMS: $0 * 100, text: $1) })
        let phrase = PhraseSplitter(maxWidth: 10_000) { Double($0.count) }.split(line, until: 100)[0]
        return (phrase.text, phrase.words)
    }

    private func isWhole(_ stretches: [LineText.Stretch], _ text: String) -> Bool {
        zip(stretches, stretches.dropFirst()).allSatisfy { $0.right == $1.left && $0.left < $0.right }
            && abs(stretches[0].left - 2) < 1.5 && abs(stretches.last!.right - 2 - LineText.width(text, size: 16)) < 1.5
    }

    @Test func wordsMeetInTheMiddleOfTheSpaceBetweenThem() {
        let (text, sung) = words(["AVA ", "To ", "Wave"])
        let stretches = LineText.stretches(of: sung, in: text, size: 16)
        #expect(stretches.map(\.word) == [0, 1, 2])
        #expect(isWhole(stretches, text))
        let space = LineText.width("AVA To", size: 16) - LineText.width("To", size: 16)
        #expect(stretches[1].left < space + 2 && stretches[1].left > LineText.width("AVA", size: 16) + 2)
    }

    @Test func textFromRightToLeftLightsUpFromTheRight() {
        let (text, sung) = words(["מנורה ", "קטנה ", "אחת"])
        let stretches = LineText.stretches(of: sung, in: text, size: 16)
        #expect(stretches.map(\.word) == [2, 1, 0])
        #expect(isWhole(stretches, text))
    }

    @Test(arguments: [["静かな", "川と", "窓"], ["ช้า", "ๆ", "นะ"], ["🪁 ", "cafe\u{301} ", "(ooh)"], ["lamp ", "מנורה ", "boat"], ["סירה ", "paper ", "קטנה"]])
    func everyScriptHasAPlaceForEachWord(texts: [String]) {
        let (text, sung) = words(texts)
        let stretches = LineText.stretches(of: sung, in: text, size: 16)
        #expect(Set(stretches.map(\.word)) == [0, 1, 2])
        #expect(isWhole(stretches, text))
    }

    @Test func smallerTextMovesTheWordsWithIt() throws {
        let line = LyricLine(startMS: 0, endMS: 700, text: "paper boats drift along", words: ["paper ", "boats ", "drift ", "along"].enumerated().map { LyricWord(startMS: $0 * 100, text: $1) })
        let schedule = LineSchedule(SyncedLyrics(timing: .words, lines: [line, LyricLine(startMS: 800, text: "x")]), splitter: PhraseSplitter(maxWidth: 120, smallestScale: 0.5) { LineText.width($0, size: 14) })
        let phrase = try #require(schedule.cue(at: 0).current)
        #expect(phrase.scale < 1)
        let view = IslandView(layout: Stage.layout)
        view.show(.init(trackID: "a", cue: schedule.cue(at: 0), time: .moving(since: start), width: 320), at: start)
        let mask = try #require(LightMeter(view)).mask
        let first = mask.locations![1].doubleValue * mask.bounds.width
        #expect(abs(first - 2 - LineText.width("paper ", size: 14 * phrase.scale)) < 3)
        #expect(mask.bounds.width < LineText.width(phrase.text, size: 14))
    }
}

/// The switch and the whole engine, by the real clock. One after the other, because the setting is shared.
@Suite(.serialized) struct HighlightSettingTests {
    private let stage: Stage
    private let canvas: Canvas

    init() {
        // Before the engine reads it.
        UserDefaults.standard.removeObject(forKey: "highlightsWords")
        stage = Stage(withWords: true)
        canvas = Canvas(stage.engine.view)
    }

    /// How far the light on the shelf is from where it should be, in words. Nil without a light.
    private func isOff() -> Double? {
        guard let meter = LightMeter(stage.engine.view), let phrase = stage.engine.display.cue?.current else { return nil }
        let now = Engine.now
        let right = [-0.02, 0, 0.02].map { slack in
            Highlight(phrase.words, time: .standing(at: stage.spotify.position + slack - (stage.engine.found?.shift ?? 0)), from: now).lit(at: now)
        }
        let shown = meter.lit(at: now)
        return shown < right[0] ? right[0] - shown : max(shown - right[2], 0)
    }

    private func isRight() -> Bool { isOff().map { $0 < 0.05 } ?? false }

    private func open(highlights: Bool = true) async -> Bool {
        stage.engine.setHighlightsWords(highlights)
        guard await stage.open() else { return false }
        guard highlights else { return true }
        return await stage.until(3) { isRight() }
    }

    /// Waits for a moment in the middle of a line.
    private func middle() async -> Bool { await stage.until(3) { (0.6...0.8).contains(stage.spotify.position.truncatingRemainder(dividingBy: 2)) } }

    @Test func offUntilTheUserTurnsItOn() async {
        let menu = StatusMenu(engine: stage.engine)
        func item() -> NSMenuItem? {
            let list = NSMenu()
            menu.menuNeedsUpdate(list)
            return list.items.first { $0.title == "Highlight Words" }
        }
        #expect(!stage.engine.highlightsWords)
        #expect(await stage.open())
        #expect(await stage.always(for: 0.5) { LightMeter(stage.engine.view) == nil && stage.engine.view.picture.time == nil })
        #expect(item()?.state == .off)
        let choice = item()
        _ = choice?.target?.perform(choice!.action!, with: choice)
        #expect(item()?.state == .on && Preferences.highlightsWords)
        #expect(await stage.until(3) { isRight() })
        stage.engine.setHighlightsWords(false)
        #expect(LightMeter(stage.engine.view) == nil && !Preferences.highlightsWords)
    }

    @Test func theLightFollowsTheSongFromLineToLine() async {
        #expect(await open())
        // During a change of lines, the new line is not in its place yet.
        #expect(await stage.always(for: 5) { isOff().map { $0 < 0.05 } ?? true })
    }

    @Test func pauseAndResumeInTheMiddleOfALine() async {
        #expect(await open())
        #expect(await middle())
        stage.spotify.pause()
        #expect(await stage.until(1.2) { stage.engine.view.picture.time.map { if case .standing = $0 { true } else { false } } ?? false })
        let held = LightMeter(stage.engine.view)?.lit(at: Engine.now)
        #expect(held != nil)
        #expect(await stage.always(for: 0.5) { LightMeter(stage.engine.view)?.lit(at: Engine.now) == held })
        stage.spotify.play(from: stage.spotify.position + 0.3)
        #expect(await stage.until(1.5) { isRight() })
        #expect(await stage.always(for: 1) { isOff().map { $0 < 0.05 } ?? true })
    }

    @Test(arguments: [61.0, 0.12, -0.12]) func aSeekOrACorrectionReachesTheLight(by step: Double) async {
        #expect(await open())
        #expect(await middle())
        stage.spotify.play(from: stage.spotify.position + step)
        try? await Task.sleep(for: .seconds(1.3))
        #expect(await stage.until(1) { isRight() })
        #expect(await stage.always(for: 1) { isOff().map { $0 < 0.05 } ?? true })
    }

    @Test func aChangedTimingReachesTheLight() async {
        #expect(await open())
        #expect(await middle())
        stage.engine.moveLyricsInSong(by: 0.1)
        #expect(await stage.until(1) { stage.engine.found?.shift == 0.1 })
        try? await Task.sleep(for: .seconds(0.3))
        #expect(await stage.until(1) { isRight() })
    }

    @Test func aSongChangeInTheMiddleOfALineTakesTheLightAway() async {
        #expect(await open())
        #expect(await middle())
        stage.spotify.play("spotify:track:b", from: 0.7)
        #expect(await stage.until(1.2) { stage.engine.state.trackID == "spotify:track:b" })
        #expect(LightMeter(stage.engine.view) == nil)
        #expect(await stage.until(4) { isRight() })
    }

    @Test func aSongWithoutWordTimesLooksAsBefore() async {
        let stage = Stage()
        stage.engine.setHighlightsWords(true)
        #expect(await stage.open())
        #expect(await stage.always(for: 2.2) { LightMeter(stage.engine.view) == nil && stage.engine.view.picture.time == nil })
        let list = NSMenu()
        StatusMenu(engine: stage.engine).menuNeedsUpdate(list)
        #expect(list.items.contains { $0.title == "This song has no times for single words" && !$0.isEnabled })
    }
}
