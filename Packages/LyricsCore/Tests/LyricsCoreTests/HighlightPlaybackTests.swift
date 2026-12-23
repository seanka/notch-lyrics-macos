import Testing
@testable import LyricsCore

/// The light on the words while somebody listens, pauses and skips.
struct HighlightPlaybackTests {
    private let a = "spotify:track:a", b = "spotify:track:b"

    /// One line of four words every three seconds, the last word half a second before the next line.
    private static func schedule(for track: String) -> LineSchedule {
        let lines = (0..<60).map { number in
            let start = 2000 + number * 3000, texts = ["\(track) ", "line ", "number ", "\(number)"]
            return LyricLine(startMS: start, text: texts.joined(), words: texts.enumerated().map { LyricWord(startMS: start + $0 * 600, text: $1) })
        }
        return LineSchedule(SyncedLyrics(timing: .words, lines: lines), splitter: PhraseSplitter(maxWidth: 1000) { Double($0.count) * 8 })
    }

    private func playing(from position: Double) -> Session {
        var session = Session()
        session.makeSchedule = Self.schedule
        session.player.play(a, from: position, at: 0.1)
        return session
    }

    private struct Light {
        var time: Double
        var shown: Double
        /// What a perfect app would show.
        var right: Double
    }

    /// Draws what the shelf says, as the app does: a new highlight only when the line or the clock changes. It takes over
    /// from the old one, unless the user has moved the lyrics.
    private func lights(_ session: Session, later: Double = 0) -> [Light] {
        var light: (index: Int, time: LyricsTime, later: Double, highlight: Highlight)?
        return session.samples.compactMap { sample in
            guard let cue = sample.display.cue, let phrase = cue.current, let time = sample.display.time else {
                light = nil
                return nil
            }
            if light?.index != cue.index { light = nil }
            if light?.time != time {
                let old = light?.later == sample.display.later ? light?.highlight : nil
                light = (cue.index, time, sample.display.later, Highlight(phrase.words, time: time, from: sample.time, after: old))
            }
            let truth = Highlight(phrase.words, time: .standing(at: sample.truth.position - later), from: sample.time)
            return Light(time: sample.time, shown: light!.highlight.lit(at: sample.time), right: truth.lit(at: sample.time))
        }
    }

    private func worst(_ lights: [Light], _ range: ClosedRange<Double>) -> Double {
        let part = lights.filter { range.contains($0.time) }
        #expect(!part.isEmpty)
        return part.map { abs($0.shown - $0.right) }.max() ?? .infinity
    }

    @Test func wordsLightUpAtTheirRealTimeAndNotEarly() {
        var session = playing(from: 1)
        session.run(until: 30)
        let lights = lights(session)
        #expect(worst(lights, 1...30) < 0.05)
        // The line is there 0.15 s before it is sung, and nothing in it is lit yet. It starts at 5 s in the song, 4.1 s on the clock.
        #expect(lights.filter { (3.96...4.09).contains($0.time) }.allSatisfy { $0.shown == 0 })
        #expect(lights.contains { (4.11...4.2).contains($0.time) && $0.shown > 0 })
    }

    @Test func aPauseHoldsTheLightAndAResumeCarriesOnFromTheNewPlace() {
        var session = playing(from: 1)
        // In the middle of a line. After the resume the song is 0.3 s further, as Spotify really does it.
        session.player.pause(at: 4.9)
        session.player.resume(at: 6.4, skipping: 0.3)
        session.run(until: 12)
        let lights = lights(session)
        let held = lights.filter { (5.05...6.35).contains($0.time) }
        #expect(!held.isEmpty && held.allSatisfy { $0.shown == held[0].shown })
        #expect(worst(lights, 1...4.85) < 0.05)
        #expect(worst(lights, 5...6.35) < 0.35)
        #expect(worst(lights, 6.7...12) < 0.05)
    }

    @Test(arguments: [100.2, 3.4, 5.4]) func aSeekMovesTheLight(to target: Double) {
        var session = playing(from: 1)
        session.player.seek(to: target, at: 5.45)
        session.run(until: 14)
        #expect(worst(lights(session), 6.7...14) < 0.05)
    }

    @Test func bufferingStopsTheLight() {
        var session = playing(from: 1)
        session.player.buffer(at: 4.4, for: 3)
        session.run(until: 14)
        let lights = lights(session)
        // It takes a reading or two to notice. After that the light stands still.
        let held = lights.filter { (6.5...7.3).contains($0.time) }
        #expect(!held.isEmpty && held.allSatisfy { $0.shown == held[0].shown })
        // The song goes on at 7.4 s, and so does the light a moment later.
        #expect(worst(lights, 7.9...14) < 0.05)
    }

    /// The song slips by 0.1 s, which nobody announces.
    @Test(arguments: [0.1, -0.1, 0.2, -0.2]) func aSilentCorrectionReachesTheLineThatIsRunning(by step: Double) {
        var session = playing(from: 1)
        session.player.seek(to: 1 + 4.3 + step, at: 4.4)
        session.run(until: 12)
        let lights = lights(session)
        #expect(worst(lights, 5.5...12) < 0.05)
        // It never goes dark again.
        let line = lights.filter { (4.2...6.6).contains($0.time) }
        #expect(zip(line, line.dropFirst()).allSatisfy { $0.shown <= $1.shown + 1e-9 })
    }

    @Test(arguments: [0.05, -0.05, 0.3, -0.3]) func aChangedDelayReachesTheLineThatIsRunning(by delay: Double) {
        for event in [ShelfState.Event.delay(delay), .shift(delay, trackID: a)] {
            var session = playing(from: 1)
            session.actions = [(4.9, event)]
            session.run(until: 12)
            #expect(worst(lights(session), 1...4.85) < 0.05)
            #expect(worst(lights(session, later: delay), 5.4...12) < 0.05)
        }
    }

    // MARK: Earlier and Later

    /// At 4.9 s the song is at 5.8 s, in the middle of the line from 5 to 8 s. Its second word was lit at 5.6 s.
    @Test(arguments: [TimingStep.normal, -TimingStep.normal, TimingStep.fine, -TimingStep.fine])
    func aPressMovesTheLightAtOnceAndExactly(by step: Double) {
        for event in [ShelfState.Event.delay(step), .shift(step, trackID: a)] {
            var session = playing(from: 1)
            session.actions = [(4.9, .movedByUser), (4.9, event)]
            session.run(until: 12)
            let lights = lights(session, later: step)
            // Not even one frame of joining.
            #expect(worst(lights, 4.91...5.2) < 0.01)
            #expect(worst(lights, 4.91...12) < 0.05)
        }
    }

    @Test func laterTakesTheLightAwayFromWordsThatAreNotDueYet() {
        var session = playing(from: 1)
        session.actions = [(4.9, .movedByUser), (4.9, .shift(TimingStep.normal, trackID: a))]
        session.run(until: 6)
        let lights = lights(session)
        #expect(lights.last { $0.time < 4.89 }!.shown == 2)
        #expect(lights.first { $0.time > 4.9 }!.shown == 1)
    }

    /// The same step from a reading. A lit word stays lit, as before.
    @Test func aReadingStillMovesTheLightGently() {
        var session = playing(from: 1)
        session.player.seek(to: 1 + 4.7 - 0.2, at: 4.8)
        session.run(until: 12)
        let line = lights(session).filter { (4.7...6.9).contains($0.time) }
        #expect(zip(line, line.dropFirst()).allSatisfy { $0.shown <= $1.shown + 1e-9 })
        #expect(worst(lights(session), 6...12) < 0.05)
    }

    @Test func aPressMovesTheLightWhilePaused() {
        var session = playing(from: 1)
        session.player.pause(at: 4.9)
        session.actions = [(5.5, .movedByUser), (5.5, .shift(TimingStep.normal, trackID: a)), (6.2, .movedByUser), (6.2, .shift(-TimingStep.normal, trackID: a))]
        session.run(until: 6.8)
        #expect(worst(lights(session), 5.2...5.49) < 0.01)
        #expect(worst(lights(session, later: TimingStep.normal), 5.51...6.19) < 0.01)
        #expect(worst(lights(session, later: -TimingStep.normal), 6.21...6.79) < 0.01)
    }

    @Test func aSongChangeInTheMiddleOfALineLeavesNoLightBehind() {
        var session = playing(from: 1)
        session.player.play(b, from: 0, at: 5)
        session.run(until: 14)
        #expect(session.secondsOfOldSong(5.1...14) == 0)
        for sample in session.samples(5.1...14) {
            #expect(sample.display.cue?.current?.text.hasPrefix(a) != true)
            #expect((sample.display.time == nil) == (sample.display.cue == nil))
        }
        #expect(worst(lights(session), 7.1...14) < 0.05)
    }

    /// Readings that change nothing must not disturb the light, or the app would hand it over again every second.
    @Test func steadyReadingsLeaveTheClockAlone() {
        var session = playing(from: 1)
        session.run(until: 20)
        #expect(Set(session.samples(1...20).compactMap(\.display.time).map { "\($0)" }).count == 1)
    }
}
