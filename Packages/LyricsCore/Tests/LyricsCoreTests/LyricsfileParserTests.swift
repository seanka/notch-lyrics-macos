import Foundation
import Testing
@testable import LyricsCore

func fixture(_ name: String) throws -> String {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/" + name, withExtension: nil))
    return try String(contentsOf: url, encoding: .utf8)
}

struct LyricsfileParserTests {
    private func lines(_ body: String) throws -> [LyricLine] {
        try LyricsfileParser.parse("version: '1.0'\nmetadata:\n  title: Invented\nlines:\n" + body).lyrics.lines
    }

    @Test func readsAFileWithRealTimes() throws {
        let file = try LyricsfileParser.parse(try fixture("two-timings-words.yaml"))
        #expect(file.title == "Invented Title")
        #expect(file.durationMS == 200_000)
        #expect(!file.isInstrumental)
        #expect(file.lyrics.timing == .words)
        #expect(file.lyrics.lines.count == 33)
        #expect(file.lyrics.lines.prefix(3).map(\.startMS) == [720, 6050, 12520])
        for line in file.lyrics.lines {
            #expect(line.words.map(\.text).joined() == line.text)
            #expect(line.words.map(\.startMS) == line.words.map(\.startMS).sorted())
        }
    }

    @Test func readsWordsWithAndWithoutAnEnd() throws {
        let line = try lines("""
        - text: paper boat
          start_ms: 720
          end_ms: 2400
          words:
          - text: 'paper '
            start_ms: 720
          - text: boat
            start_ms: 1310
            end_ms: 2100
        """)[0]
        #expect(line.words == [LyricWord(startMS: 720, text: "paper "), LyricWord(startMS: 1310, endMS: 2100, text: "boat")])
        #expect(line.endMS == 2100)
    }

    @Test func lineEndCountsOnlyWhenThereAreWords() throws {
        let result = try lines("""
        - text: copper river
          start_ms: 13240
          end_ms: 18100
          words: []
        - text: ''
          start_ms: 18100
          end_ms: 26580
        - text: little lamp
          start_ms: 26580
          end_ms: 31000
        """)
        #expect(result.map(\.endMS) == [18100, nil])
        #expect(result.map(\.text) == ["copper river", "little lamp"])
    }

    @Test(arguments: ["yes", "no", "Null", "12", "1.5", "~", "on"])
    func wordsThatYAMLTreatsSpeciallyStayText(word: String) throws {
        #expect(try lines("- text: \(word)\n  start_ms: 1000")[0].text == word)
    }

    @Test func readsQuotedText() throws {
        #expect(try lines("- text: 'it''s: a \"lamp\" # here'\n  start_ms: 1")[0].text == "it's: a \"lamp\" # here")
        #expect(try lines(#"- text: "say \"hi\" \u00e9\x41 \\ done""# + "\n  start_ms: 1")[0].text == #"say "hi" éA \ done"#)
        #expect(try lines("- text: don't stop\n  start_ms: 1")[0].text == "don't stop")
    }

    @Test func joinsTextThatRunsOverSeveralLines() throws {
        let result = try lines("""
        - text: '"copper river (one!
            two!)'
          start_ms: 1000
          words:
          - text: '"copper river (one!
              two!)'
            start_ms: 1000
        - text: little
            lamp
          start_ms: 2000
        - text: "seven win\\
            dows"
          start_ms: 3000
        """)
        #expect(result.map(\.text) == ["\"copper river (one! two!)", "little lamp", "seven windows"])
        #expect(result[0].words[0].text == "\"copper river (one! two!)")
    }

    @Test func ignoresFieldsItDoesNotKnow() throws {
        let file = try LyricsfileParser.parse("""
        # a comment
        version: '1.1'
        metadata:
          title: Invented
          tags:
            - name: something new
        lines:
          - text: indented list
            start_ms: 500
            singer: second voice
        plain: |-
          - text: not an entry

          version: nor this
        """)
        #expect(file.lyrics.lines == [LyricLine(startMS: 500, text: "indented list")])
    }

    @Test func readsAnInstrumental() throws {
        let file = try LyricsfileParser.parse("version: '1.0'\nmetadata:\n  title: Invented\n  instrumental: true\nlines: []\n")
        #expect(file.isInstrumental)
        #expect(file.lyrics.lines.isEmpty)
        #expect(file.lyrics.timing == .lines)
    }

    @Test func handlesWindowsLineEndings() throws {
        #expect(try LyricsfileParser.parse("version: '1.0'\r\nlines:\r\n- text: lamp\r\n  start_ms: 5\r\n").lyrics.lines.count == 1)
    }

    @Test func rejectsWhatItDoesNotUnderstand() {
        #expect(throws: LyricsfileError.unsupportedVersion) { try LyricsfileParser.parse("version: '2.0'\nlines: []") }
        #expect(throws: LyricsfileError.unsupportedVersion) { try LyricsfileParser.parse("lines: []") }
        #expect(throws: LyricsfileError.invalidField("start_ms")) { try lines("- text: a") }
        #expect(throws: LyricsfileError.invalidField("start_ms")) { try lines("- text: a\n  start_ms: soon") }
        #expect(throws: LyricsfileError.unrecognised(line: 5)) { try lines("- text: 'never closed\n  start_ms: 1") }
        #expect(throws: LyricsfileError.unrecognised(line: 7)) { try lines("- text: a\n  start_ms: 1\n  ???\n") }
        #expect(throws: LyricsfileError.unrecognised(line: 5)) { try lines("- text: &anchor a\n  start_ms: 1") }
        #expect(throws: LyricsfileError.self) { try LyricsfileParser.parse("<html>busy</html>") }
        #expect(throws: LyricsfileError.self) { try LyricsfileParser.parse("") }
    }

    /// A document made to do harm. Without a limit it crashes the app every time the song plays.
    @Test(arguments: [100, 5000])
    func aDocumentWithTooManyLevelsIsRejected(levels: Int) {
        let nested = (1...levels).map { String(repeating: " ", count: $0) + "a:" }.joined(separator: "\n")
        #expect(throws: LyricsfileError.self) { try LyricsfileParser.parse("version: '1.0'\nmetadata:\n\(nested)\nlines: []\n") }
    }
}
