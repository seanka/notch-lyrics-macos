import Testing
@testable import LyricsCore

struct LRCParserTests {
    @Test func readsTimesInEveryPrecision() {
        let lyrics = LRCParser.parse("""
        [00:07.80] copper river
        [00:12.915]little lamp
        [01:02] seven windows
        [01:05.5] paper boat
        [100:00:25] very long song
        """)
        #expect(lyrics.timing == .lines)
        #expect(lyrics.lines.map(\.startMS) == [7800, 12915, 62000, 65500, 6_000_250])
        #expect(lyrics.lines.map(\.text) == ["copper river", "little lamp", "seven windows", "paper boat", "very long song"])
    }

    @Test func skipsHeadersAndUnknownLines() {
        let lyrics = LRCParser.parse("\u{FEFF}[ar:Invented Artist]\r\n[length: 03:20]\r\nno time here\r\n[00:01.00] first\r\n")
        #expect(lyrics.lines == [LyricLine(startMS: 1000, text: "first")])
    }

    @Test func repeatedLineAppearsAtEachOfItsTimes() {
        let lyrics = LRCParser.parse("[00:30.00] [00:10.00] chorus words\n[00:20.00] verse words")
        #expect(lyrics.lines.map(\.startMS) == [10000, 20000, 30000])
        #expect(lyrics.lines.map(\.text) == ["chorus words", "verse words", "chorus words"])
    }

    @Test func blankTimeStampEndsTheLineBeforeIt() {
        let lyrics = LRCParser.parse("[00:02.00]\n[00:07.80] copper river\n[00:11.00] \n[00:13.00]\n[00:20.00] little lamp")
        #expect(lyrics.lines == [
            LyricLine(startMS: 7800, endMS: 11000, text: "copper river"),
            LyricLine(startMS: 20000, text: "little lamp"),
        ])
    }

    @Test func ofLinesOnOneTimeStampTheFirstIsKept() {
        let lyrics = LRCParser.parse("[00:05.00] original words\n[00:05.00] translated words\n[00:05.00] original words\n[00:09.00] next")
        #expect(lyrics.lines.count == 2)
        #expect(lyrics.lines[0].text == "original words")
    }

    @Test func whatIsTooLongToBeALyricIsLeftOut() {
        let long = String(repeating: "la ", count: 400)
        #expect(LRCParser.parse("[00:01.00] a\n[00:02.00] \(long)\n[00:03.00] b").lines.map(\.text) == ["a", "b"])
        let many = (0..<5000).map { "[\($0 / 60):\($0 % 60 < 10 ? "0" : "")\($0 % 60).00] la" }.joined(separator: "\n")
        #expect(LRCParser.parse(many).lines.count <= 2000)
    }

    @Test func positiveOffsetMovesLyricsEarlier() {
        #expect(LRCParser.parse("[offset:+500]\n[00:10.00] a").lines[0].startMS == 9500)
        #expect(LRCParser.parse("[00:10.00] a\n[Offset: -250]").lines[0].startMS == 10250)
        #expect(LRCParser.parse("[offset:5000]\n[00:01.00] a").lines[0].startMS == 0)
    }

    @Test func removesWordTimesInsideALine() {
        let lyrics = LRCParser.parse("[00:12.00] <00:12.00> paper <00:12.40> boat  [echo]")
        #expect(lyrics.lines[0].text == "paper boat [echo]")
    }

    @Test func keepsWhatOnlyLooksLikeATime() {
        let lyrics = LRCParser.parse("""
        [00:01.00] <00:01.2345> paper <3 boat <00:02.5>s<
        [00:02.] no
        [0002:01] no
        [00:003] no
        [00:04.00 no
        [offset:+1000] no
        [00:05.00] yes
        """)
        #expect(lyrics.lines.map(\.startMS) == [1000, 5000])
        #expect(lyrics.lines.map(\.text) == ["<00:01.2345> paper <3 boat s<", "yes"])
    }

    /// Searching for "a digit" once found these too, and then turning them into a number stopped the app.
    @Test func skipsTimesInOtherDigits() {
        let lyrics = LRCParser.parse("[٠٠:٠١.٠٠] a\n[offset:٥٠٠]\n[00:02.00] <٠٠:٠٢.٠٠> b")
        #expect(lyrics.lines == [LyricLine(startMS: 2000, text: "<٠٠:٠٢.٠٠> b")])
    }

    @Test func textWithoutAnyTimesGivesNoLines() {
        #expect(LRCParser.parse("").lines.isEmpty)
        #expect(LRCParser.parse("just\nplain words").lines.isEmpty)
    }

    @Test func readsAFileWithRealTimes() throws {
        let lyrics = LRCParser.parse(try fixture("two-timings-lines.txt"))
        #expect(lyrics.lines.count == 30)
        #expect(lyrics.lines.prefix(3).map(\.startMS) == [7800, 12910, 18960])
    }
}
