import Testing
@testable import LyricsCore

struct TimingPickerTests {
    private func lyrics(_ timing: SyncedLyrics.Timing, shift: Int = 0, _ texts: [String]) -> SyncedLyrics {
        SyncedLyrics(timing: timing, lines: texts.enumerated().map {
            LyricLine(startMS: 5000 + $0.offset * 3000 + shift, text: $0.element)
        })
    }

    private let texts = ["Paper boats, along", "the copper river", "seven little lamps", "quiet now"]

    @Test func wordTimingWinsIfTheTextIsTheSame() {
        let words = lyrics(.words, shift: 100, ["paper boats along", "The copper river!", "seven little lamps", "quiet now"])
        let choice = TimingPicker.pick(lines: lyrics(.lines, texts), document: words)
        #expect(choice == .init(lyrics: words, isUnsure: false))
    }

    @Test func largeDifferenceIsMarkedUnsure() {
        let words = lyrics(.words, shift: -400, texts)
        #expect(TimingPicker.pick(lines: lyrics(.lines, texts), document: words) == .init(lyrics: words, isUnsure: true))
    }

    @Test func differentTextLosesToTheLines() {
        let lines = lyrics(.lines, texts)
        let words = lyrics(.words, ["orange windows", "under the velvet station", "seven little lamps", "morning"])
        #expect(TimingPicker.pick(lines: lines, document: words)?.lyrics == lines)
    }

    @Test func eitherOneAloneIsEnough() {
        let lines = lyrics(.lines, texts)
        let none = SyncedLyrics(timing: .lines, lines: [])
        #expect(TimingPicker.pick(lines: lines, document: nil)?.lyrics == lines)
        #expect(TimingPicker.pick(lines: none, document: lines)?.lyrics == lines)
        #expect(TimingPicker.pick(lines: nil, document: none) == nil)
    }

    @Test func repeatedLinesDoNotConfuseTheComparison() {
        let chorus = ["seven little lamps", "quiet now", "seven little lamps", "orange window"]
        let difference = LyricsProfile(lyrics(.lines, chorus)).difference(LyricsProfile(lyrics(.words, shift: 7000, chorus)))
        #expect(abs(difference - 7) < 1e-9)
    }

    @Test func comparesTextWithoutSpacesByCharacter() {
        #expect(LyricsProfile(lyrics(.lines, ["静川窓駅"])).overlap(LyricsProfile(lyrics(.words, ["静川 窓灯"]))) == 0.75)
    }

    /// Real times of a record whose two timings are seconds apart, with invented text.
    @Test func realRecordWithTwoTimings() throws {
        let lines = LRCParser.parse(try fixture("two-timings-lines.txt"))
        let words = try LyricsfileParser.parse(fixture("two-timings-words.yaml")).lyrics
        let choice = try #require(TimingPicker.pick(lines: lines, document: words))
        #expect(choice.isUnsure)
        #expect(choice.lyrics.timing == .words)
    }
}
