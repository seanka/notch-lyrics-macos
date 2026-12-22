import Testing
@testable import LyricsCore

struct SyncedLyricsTests {
    private let lyrics = LRCParser.parse("[00:07.80] one\n[00:12.91] two\n[00:18.96] three")

    @Test func findsTheLineThatStartedLast() {
        #expect(lyrics.lineIndex(at: 0) == nil)
        #expect(lyrics.lineIndex(at: 7.799) == nil)
        #expect(lyrics.lineIndex(at: 7.8) == 0)
        #expect(lyrics.lineIndex(at: 12.9) == 0)
        #expect(lyrics.lineIndex(at: 12.91) == 1)
        #expect(lyrics.lineIndex(at: 500) == 2)
        #expect(SyncedLyrics(timing: .lines, lines: []).lineIndex(at: 5) == nil)
    }
}
