import Testing
@testable import LyricsCore

struct HighlightTests {
    /// Three words at 10, 11 and 12 s.
    private let words = [SungWord(place: 0..<5, start: 10, end: 10.6), SungWord(place: 6..<10, start: 11, end: 12), SungWord(place: 11..<14, start: 12, end: 12.5)]
    /// The song started at 100 on the clock, so the first word is due at 110.
    private let time = LyricsTime.moving(since: 100)
    /// Half of the time a word takes to light up.
    private let half = Highlight.fade / 2

    private func isClose(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

    /// The light never goes back, and its moments are in order.
    private func isSteady(_ light: Highlight) -> Bool {
        zip(light.moments, light.moments.dropFirst()).allSatisfy { $0.time <= $1.time && $0.lit <= $1.lit }
    }

    @Test func eachWordLightsUpAtItsStartAndNotBefore() {
        let light = Highlight(words, time: time, from: 109.85)
        #expect(light.lit(at: 109.85) == 0)
        #expect(light.lit(at: 109.999) == 0)
        #expect(isClose(light.lit(at: 110 + half), 0.5))
        #expect(isClose(light.lit(at: 110 + 2 * half), 1))
        #expect(light.lit(at: 110.99) == 1)
        #expect(isClose(light.lit(at: 111 + half), 1.5))
        #expect(isClose(light.lit(at: 112 + 2 * half), 3))
        #expect(light.lit(at: 500) == 3)
        #expect(isSteady(light))
    }

    @Test func fastWordsDoNotWaitForEachOther() {
        let fast = (0..<4).map { SungWord(place: $0..<$0 + 1, start: 10 + Double($0) * 0.05, end: 10.05 + Double($0) * 0.05) }
        let light = Highlight(fast, time: time, from: 109)
        #expect(isClose(light.lit(at: 110.05), 1))
        #expect(isClose(light.lit(at: 110.15), 3))
        #expect(isClose(light.lit(at: 110.15 + 2 * half), 4))
        #expect(isSteady(light))
    }

    @Test func wordsAtTheSameMomentAreAllLit() {
        let light = Highlight([10, 10, 10].map { SungWord(place: 0..<1, start: $0, end: $0) }, time: time, from: 109)
        #expect(light.lit(at: 109.99) == 0)
        #expect(isClose(light.lit(at: 110 + 2 * half), 3))
        #expect(isSteady(light))
    }

    @Test func startingInTheMiddleLightsWhatWasSung() {
        let light = Highlight(words, time: time, from: 111 + half)
        #expect(isClose(light.lit(at: 111 + half), 1.5))
        #expect(Highlight(words, time: time, from: 111.5).lit(at: 111.5) == 2)
        #expect(Highlight(words, time: time, from: 200).moments == [.init(time: 200, lit: 3)])
        #expect(Highlight([], time: time, from: 200).moments == [.init(time: 200, lit: 0)])
    }

    // MARK: When the clock changes

    @Test func aPauseStopsTheLightWhereItIs() {
        let playing = Highlight(words, time: time, from: 109.85)
        // The pause is noticed late, so the light is ahead.
        let paused = Highlight(words, time: .standing(at: 11), from: 111 + half, after: playing)
        #expect(paused.moments.count == 1)
        #expect(isClose(paused.lit(at: 111 + half), 1.5))
        #expect(paused.lit(at: 113) == paused.lit(at: 111 + half))
    }

    @Test func afterAPauseItGoesOnFromTheNewReading() {
        let paused = Highlight(words, time: .standing(at: 10.9), from: 110.9)
        // 0.2 s further than before the pause: caught up with in a moment, then right.
        let resumed = Highlight(words, time: .moving(since: 103), from: 114.1, after: paused)
        #expect(isClose(resumed.lit(at: 114.1), 1))
        #expect(isClose(resumed.lit(at: 114.25), 2))
        #expect(resumed.lit(at: 114.99) == 2)
        #expect(isClose(resumed.lit(at: 115 + half), 2.5))
        #expect(isSteady(resumed))
    }

    @Test(arguments: [0.04, 0.1, 0.2, 0.249]) func aSmallStepForwardIsCaughtUpWith(by step: Double) {
        let old = Highlight(words, time: time, from: 109.85)
        let new = Highlight(words, time: .moving(since: 100 - step), from: 110.95, after: old)
        #expect(new.lit(at: 110.95) == 1)
        let fresh = Highlight(words, time: .moving(since: 100 - step), from: 110.95)
        for later in [0.15, 0.2, 0.5, 1.05] { #expect(isClose(new.lit(at: 110.95 + later), fresh.lit(at: 110.95 + later))) }
        #expect(isSteady(new))
    }

    @Test(arguments: [0.04, 0.1, 0.2, 0.249]) func aSmallStepBackNeverTakesTheLightAway(by step: Double) {
        let old = Highlight(words, time: time, from: 109.85)
        let new = Highlight(words, time: .moving(since: 100 + step), from: 111 + half, after: old)
        #expect(isClose(new.lit(at: 111 + half), 1.5))
        #expect(isClose(new.lit(at: 111 + half + step), 1.5))
        #expect(isClose(new.lit(at: 111 + 2 * half + step), 2))
        #expect(isClose(new.lit(at: 111.99 + step), 2))
        #expect(new.lit(at: 112.05 + step) > 2)
        #expect(isSteady(new))
    }

    /// Several corrections in a row must not add up to a light that is wrong for good.
    @Test func afterManyCorrectionsItIsStillRight() {
        var light = Highlight(words, time: time, from: 109.85)
        var since = 100.0
        for (index, step) in [0.2, -0.1, 0.2, -0.24, 0.05].enumerated() {
            since += step
            light = Highlight(words, time: .moving(since: since), from: 110 + Double(index) * 0.2, after: light)
            #expect(isSteady(light))
        }
        #expect(isClose(light.lit(at: since + 12 + half), 2.5))
    }

    @Test(arguments: [(10.5, 1), (3, 0), (60, 3)]) func aSeekJumps(to position: Double, lit: Double) {
        let old = Highlight(words, time: time, from: 109.85)
        let new = Highlight(words, time: .moving(since: 111.5 - position), from: 111.5, after: old)
        #expect(new.lit(at: 111.5) == lit)
    }

    @Test func anySequenceOfChangesEndsUpRight() {
        var dice = SystemRandomNumberGenerator()
        for _ in 0..<5000 {
            var start = 10.0
            let words = (0..<Int.random(in: 1...12, using: &dice)).map { index in
                start += Double.random(in: 0...0.8, using: &dice)
                return SungWord(place: index..<index + 1, start: start, end: start)
            }
            var now = 109.0
            var light = Highlight(words, time: time, from: now)
            var last = time
            for _ in 0..<Int.random(in: 1...6, using: &dice) {
                now += Double.random(in: 0...2, using: &dice)
                let position = last.position(at: now) + Double.random(in: -0.4...0.4, using: &dice)
                last = Bool.random(using: &dice) ? .standing(at: position) : .moving(since: now - position)
                light = Highlight(words, time: last, from: now, after: light)
                #expect(isSteady(light))
            }
            // Once any waiting and joining is over, it shows what a fresh one would.
            let fresh = Highlight(words, time: last, from: now)
            #expect(light.lit(at: now + 0.3) >= fresh.lit(at: now + 0.3) - 1e-9)
            if case .moving = last { #expect(isClose(light.lit(at: now + 30), fresh.lit(at: now + 30))) }
        }
    }
}
