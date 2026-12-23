import Testing
@testable import LyricsCore

struct LineScheduleTests {
    private let splitter = PhraseSplitter(maxWidth: 200) { Double($0.count) * 10 }

    private func schedule(_ lines: [(start: Double, end: Double?, text: String)]) -> LineSchedule {
        LineSchedule(SyncedLyrics(timing: .lines, lines: lines.map {
            LyricLine(startMS: Int($0.start * 1000), endMS: $0.end.map { Int($0 * 1000) }, text: $0.text)
        }), splitter: splitter)
    }

    @Test func opensShortlyBeforeTheFirstLine() {
        let song = schedule([(10, nil, "lamp"), (13, nil, "river")])
        #expect(!song.cue(at: 0).isOpen)
        #expect(!song.cue(at: 9.39).isOpen)
        #expect(song.cue(at: 9.41).isOpen)
        #expect(song.cue(at: 9.41).current == nil)
        #expect(song.cue(at: 9.41).next?.text == "lamp")
        #expect(song.cue(at: 9.86).current?.text == "lamp")
        #expect(song.cue(at: 9.86).next?.text == "river")
        #expect(song.cue(at: 12.86).next == nil)
    }

    @Test func staysOpenInAShortBreak() {
        let song = schedule([(10, 12, "lamp"), (19.9, nil, "river")])
        #expect(song.cue(at: 19).isOpen)
        #expect(song.cue(at: 19).current?.text == "lamp")
    }

    @Test func closesInALongBreakAndReopens() {
        let song = schedule([(10, 12, "lamp"), (20, nil, "river")])
        #expect(song.cue(at: 12.4).isOpen)
        #expect(!song.cue(at: 12.6).isOpen)
        #expect(!song.cue(at: 19.3).isOpen)
        #expect(song.cue(at: 19.5).isOpen)
        #expect(song.cue(at: 19.5).current == nil)
        #expect(song.cue(at: 19.86).current?.text == "river")
    }

    @Test(arguments: [(21.9, true), (22.1, false)]) func withoutAnEndOnlyALargeGapCloses(next: Double, isOpen: Bool) {
        let song = schedule([(10, nil, "lamp"), (next, nil, "river")])
        #expect(song.cue(at: 17.9).isOpen)
        #expect(song.cue(at: 18.1).isOpen == isOpen)
    }

    @Test func closesAfterTheLastLine() {
        #expect(!schedule([(10, 12, "lamp")]).cue(at: 13).isOpen)
        #expect(schedule([(10, nil, "lamp")]).cue(at: 17.9).isOpen)
        #expect(!schedule([(10, nil, "lamp")]).cue(at: 18.1).isOpen)
    }

    @Test func aSplitLineShowsItsSecondPhraseBelowTheFirst() {
        let song = schedule([(10, 14, "Paper boats along the copper river"), (14, nil, "lamp")])
        #expect(song.widestLine == 340)
        #expect(song.cue(at: 10).current?.text == "Paper boats along")
        #expect(song.cue(at: 10).next?.text == "the copper river")
        #expect(song.cue(at: 13).current?.text == "the copper river")
        #expect(song.cue(at: 13).next?.text == "lamp")
        #expect(song.cues.map(\.position) == song.cues.map(\.position).sorted())
    }

    @Test func aSongWithoutLinesNeverOpens() {
        let song = schedule([])
        #expect(!song.cue(at: 10).isOpen)
        #expect(song.nextCue(after: 0) == nil)
    }
}
