import Testing
@testable import LyricsCore

struct PhraseSplitterTests {
    /// Ten points per character, so 200 points hold 20 characters.
    private let splitter = PhraseSplitter(maxWidth: 200) { Double($0.count) * 10 }

    private func line(_ text: String, from start: Int = 10_000, to end: Int? = nil, words: [LyricWord] = []) -> LyricLine {
        LyricLine(startMS: start, endMS: end, text: text, words: words)
    }

    @Test func shortLineStaysWhole() {
        #expect(splitter.split(line("Seven little lamps"), until: 10.2) == [Phrase(text: "Seven little lamps", start: 10)])
    }

    @Test func aLineThatCannotFitIsNotMeasuredAgainAndAgain() {
        var measured = 0
        let splitter = PhraseSplitter(maxWidth: 200) { measured += 1; return Double($0.count) * 10 }
        let text = String(repeating: "la ", count: 300) + "la"
        #expect(splitter.split(line(text), until: 100) == [Phrase(text: text, start: 10, scale: 200 / 9020)])
        #expect(measured == 1)
    }

    @Test func longLineBecomesTwoPhrases() {
        let phrases = splitter.split(line("Paper boats along the copper river", to: 14_000), until: 14)
        #expect(phrases.map(\.text) == ["Paper boats along", "the copper river"])
        // 15 of 29 letters have been sung by then.
        #expect(abs(phrases[1].start - (10 + 4 * 15.0 / 29)) < 1e-9)
        #expect(phrases.allSatisfy { $0.scale == 1 })
    }

    @Test func cutsAfterPunctuationIfThatIsCloseToTheMiddle() {
        let phrases = splitter.split(line("Seven lamps, under the river"), until: 20)
        #expect(phrases.map(\.text) == ["Seven lamps,", "under the river"])
    }

    @Test func usesTheTimeOfTheWord() {
        let texts = ["Paper ", "boats ", "along ", "the ", "copper ", "river"]
        let starts = [10_000, 10_400, 10_900, 12_345, 12_600, 13_000]
        let words = zip(texts, starts).map { LyricWord(startMS: $1, text: $0) }
        let phrases = splitter.split(line("Paper boats along the copper river", to: 13_800, words: words), until: 15)
        #expect(phrases.map(\.text) == ["Paper boats along", "the copper river"])
        #expect(phrases[1].start == 12.345)
    }

    @Test func aLongWaitForTheNextLineDoesNotDelayTheSecondPhrase() {
        // The next line comes a minute later, and nobody knows when the singing ends.
        let phrases = splitter.split(line("Paper boats along the copper river"), until: 70)
        #expect(phrases[1].start < 13)
    }

    @Test func movesTheCutIfAPhraseWouldFlashBy() {
        // Cut in the middle, the second phrase would stay only 0.5 s.
        let texts = ["Paper ", "boats ", "along ", "the ", "copper"]
        let starts = [10_000, 10_300, 11_000, 11_500, 11_600]
        let words = zip(texts, starts).map { LyricWord(startMS: $1, text: $0) }
        let phrases = splitter.split(line("Paper boats along the copper", to: 12_000, words: words), until: 12)
        #expect(phrases.map(\.text) == ["Paper boats", "along the copper"])
    }

    @Test func lineTooFastToSplitGetsSmallerText() {
        let text = "Paper boats along the copper"
        let phrases = splitter.split(line(text, to: 11_000), until: 11)
        #expect(phrases.map(\.text) == [text])
        #expect(phrases[0].scale == 0.7)
        #expect(280 * phrases[0].scale <= 200)
    }

    /// At 0.8 the line needs three phrases, which cannot all stay 0.9 s. At 0.6 two are enough.
    @Test func phrasesChangeFasterBeforeTextGetsTooSmall() {
        let text = "Paper boats along the copper river under seven orange"
        var splitter = splitter
        splitter.smallestScale = 0.8
        let phrases = splitter.split(line(text, to: 12_100), until: 12.1)
        #expect(phrases.count == 3)
        #expect(phrases.allSatisfy { $0.scale == 0.8 })
        let stays = zip(phrases, phrases.dropFirst().map(\.start) + [12.1]).map { $1 - $0.start }
        #expect(stays.min()! < 0.9 && stays.min()! >= 0.5)
        // With smaller text allowed, there is no hurry.
        #expect(self.splitter.split(line(text, to: 12_100), until: 12.1).map(\.scale) == [0.6, 0.6])
    }

    @Test func aHurryNeverGoesBelowHalfASecond() {
        var splitter = splitter
        splitter.smallestScale = 0.8
        let text = "Paper boats along the copper river under seven orange"
        #expect(splitter.split(line(text, to: 10_900), until: 10.9).map(\.text) == [text])
    }

    @Test func nothingIsEverCutOff() {
        let text = String(repeating: "seven little lamps ", count: 8).trimmingCharacters(in: .whitespaces)
        let phrases = splitter.split(line(text, to: 10_500), until: 10.5)
        #expect(phrases.map(\.text) == [text])
        #expect(abs(phrases[0].scale * splitter.measure(text) - 200) < 1e-9)
    }

    @Test func splitsTextWrittenWithoutSpaces() {
        // "Quiet river, orange window, little lamp" as invented words, repeated until it is too long.
        let text = "静かな川とオレンジの窓と小さなランプと静かな駅"
        let phrases = splitter.split(line(text, to: 16_000), until: 16)
        #expect(phrases.count == 2)
        #expect(phrases.map(\.text).joined() == text)
    }

    @Test func randomLinesKeepEveryRule() {
        var dice = SystemRandomNumberGenerator()
        let vocabulary = ["a", "the", "river,", "copper", "windows", "harbour.", "orange", "under", "velvet", "station"]
        for _ in 0..<3000 {
            let words = (0..<Int.random(in: 1...30, using: &dice)).map { _ in vocabulary.randomElement(using: &dice)! }
            let text = words.joined(separator: " ")
            let until = 10 + Double.random(in: 0.2...12, using: &dice)
            let phrases = splitter.split(line(text, to: Bool.random(using: &dice) ? Int(until * 1000) : nil), until: until)

            #expect(phrases.map(\.text).joined(separator: " ") == text)
            #expect(phrases[0].start == 10)
            #expect(phrases.allSatisfy { splitter.measure($0.text) * $0.scale <= 200.001 })
            guard phrases.count > 1 else { continue }
            let ends = phrases.dropFirst().map(\.start) + [until]
            let stays = zip(phrases, ends).map { $1 - $0.start }
            #expect(stays.allSatisfy { $0 >= 0.5 - 1e-9 })
            // Only at the smallest size may they be in a hurry.
            #expect(phrases[0].scale == splitter.smallestScale || stays.allSatisfy { $0 >= 0.9 - 1e-9 })
        }
    }
}
