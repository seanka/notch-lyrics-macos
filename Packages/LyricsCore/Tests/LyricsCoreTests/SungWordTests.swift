import Testing
@testable import LyricsCore

struct SungWordTests {
    /// Ten points per character, so 200 points hold 20 characters.
    private let splitter = PhraseSplitter(maxWidth: 200) { Double($0.count) * 10 }

    private func words(_ list: [(Int, Int?, String)]) -> [LyricWord] {
        list.map { LyricWord(startMS: $0.0, endMS: $0.1, text: $0.2) }
    }

    /// Every word of a phrase as text, so a wrong place is easy to see.
    private func texts(_ phrase: Phrase) -> [String] {
        let units = Array(phrase.text.utf16)
        return phrase.words.map { String(decoding: units[$0.place], as: UTF16.self) }
    }

    private func isInOrder(_ words: [SungWord]) -> Bool {
        words.allSatisfy { $0.start <= $0.end } && zip(words, words.dropFirst()).allSatisfy { $0.end <= $1.start && $0.place.upperBound <= $1.place.lowerBound }
    }

    @Test func aShortLineKeepsAllItsWords() {
        let line = LyricLine(startMS: 720, text: "paper boat", words: words([(720, nil, "paper "), (1310, 2100, "boat")]))
        let phrase = splitter.split(line, until: 5)[0]
        #expect(texts(phrase) == ["paper", "boat"])
        #expect(phrase.words == [SungWord(place: 0..<5, start: 0.72, end: 1.31), SungWord(place: 6..<10, start: 1.31, end: 2.1)])
    }

    @Test func withLineTimingThereAreNoWords() {
        #expect(splitter.split(LyricLine(startMS: 0, endMS: 4000, text: "paper boat"), until: 5)[0].words.isEmpty)
        #expect(splitter.split(LyricLine(startMS: 0, endMS: 4000, text: "Paper boats along the copper river"), until: 5).allSatisfy { $0.words.isEmpty })
    }

    /// One time for everything would light up the whole line at once, or sweep across it evenly. Both are made up.
    @Test func oneTimeForSeveralWordsIsNoWordTiming() {
        let line = LyricLine(startMS: 0, text: "paper boat", words: words([(0, 900, "paper boat")]))
        #expect(line.sungWords().isEmpty)
        #expect(LyricLine(startMS: 0, text: "lamp", words: words([(0, 900, "lamp")])).sungWords().count == 1)
    }

    @Test func eachPhraseGetsItsOwnWords() {
        let line = LyricLine(startMS: 10_000, endMS: 13_800, text: "Paper boats along the copper river", words: words([
            (10_000, nil, "Paper "), (10_400, nil, "boats "), (10_900, nil, "along "), (12_345, nil, "the "), (12_600, nil, "copper "), (13_000, 13_800, "river"),
        ]))
        let phrases = splitter.split(line, until: 15)
        #expect(phrases.map(texts) == [["Paper", "boats", "along"], ["the", "copper", "river"]])
        #expect(phrases[0].words.map(\.start) == [10, 10.4, 10.9])
        #expect(phrases[1].words.map(\.start) == [12.345, 12.6, 13])
        #expect(phrases[1].words[0].start == phrases[1].start)
        #expect(phrases[1].words[0].place == 0..<3)
    }

    @Test func aLineWithSmallerTextKeepsItsWords() {
        let line = LyricLine(startMS: 10_000, endMS: 11_000, text: "Paper boats along the copper", words: words([
            (10_000, nil, "Paper "), (10_200, nil, "boats "), (10_400, nil, "along "), (10_600, nil, "the "), (10_700, 11_000, "copper"),
        ]))
        let phrases = splitter.split(line, until: 11)
        #expect(phrases.count == 1 && phrases[0].scale < 1)
        #expect(texts(phrases[0]) == ["Paper", "boats", "along", "the", "copper"])
    }

    // MARK: What real files contain

    @Test func withoutAnEndAWordLastsUntilTheNextButNotForever() {
        let line = LyricLine(startMS: 0, text: "I drift away", words: words([(0, nil, "I "), (3000, nil, "drift "), (3400, nil, "away")]))
        // "I" is guessed to be short, "drift" runs into the next word, and nobody knows about the last.
        #expect(line.sungWords().map(\.end) == [0.25, 3.4, 4])
    }

    @Test func overlappingWordsEndWhereTheNextBegins() {
        let line = LyricLine(startMS: 0, text: "paper boat", words: words([(0, 1500, "paper "), (1000, 1800, "boat")]))
        #expect(line.sungWords().map(\.end) == [1, 1.8])
    }

    @Test func timeNeverRunsBackwards() {
        let line = LyricLine(startMS: 1000, text: "one lamp two", words: words([(400, 300, "one "), (2000, 2500, "lamp "), (1500, 1700, "two")]))
        let sung = line.sungWords()
        #expect(sung.map(\.start) == [1, 2, 2])
        #expect(isInOrder(sung))
    }

    @Test func repeatedWordsEachKeepTheirPlace() {
        let line = LyricLine(startMS: 0, text: "row row row the row boat", words: words([
            (0, nil, "row "), (500, nil, "row "), (1000, nil, "row "), (1500, nil, "the "), (1700, nil, "row "), (2000, nil, "boat"),
        ]))
        #expect(line.sungWords().map(\.place.lowerBound) == [0, 4, 8, 12, 16, 20])
    }

    @Test func otherSpacesDoNotMatter() {
        let line = LyricLine(startMS: 0, text: "paper boat now", words: words([(0, nil, "paper"), (400, nil, "  boat"), (600, nil, " "), (800, nil, "\tnow \n")]))
        #expect(line.sungWords().map(\.place) == [0..<5, 6..<10, 11..<14])
    }

    @Test func wordsThatAreNotTheLineAreNotUsed() {
        func count(_ texts: [String]) -> Int {
            LyricLine(startMS: 0, text: "paper boat", words: words(texts.enumerated().map { ($0 * 100, nil, $1) })).sungWords().count
        }
        #expect(count(["paper ", "boat"]) == 2)
        #expect(count(["paper ", "boats"]) == 0)
        #expect(count(["paper "]) == 0)
        #expect(count(["pa", "per "]) == 0)
        #expect(count(["paper ", "boat ", "now"]) == 0)
        #expect(count(["paper ", "coat"]) == 0)
        #expect(count(["", " "]) == 0)
    }

    /// An emoji takes two UTF-16 units, and an accent can be a letter of its own.
    @Test func placesCountTheWayTextDrawingDoes() {
        let line = LyricLine(startMS: 0, text: "🪁 cafe\u{301} lamp", words: words([(0, nil, "🪁 "), (100, nil, "cafe\u{301} "), (200, nil, "lamp")]))
        #expect(line.sungWords().map(\.place) == [0..<2, 3..<8, 9..<13])
    }

    @Test func textWithoutSpacesIsCutInsideAWordIfItHasToBe() {
        // Timed in larger pieces than the words at which it may be cut.
        let line = LyricLine(startMS: 10_000, text: "静かな川とオレンジの窓と小さなランプと静かな駅", words: words([
            (10_000, 13_000, "静かな川とオレンジの窓と小さ"), (13_000, 16_000, "なランプと静かな駅"),
        ]))
        let phrases = splitter.split(line, until: 16)
        #expect(phrases.count == 2)
        #expect(phrases.map { texts($0).joined() } == phrases.map(\.text))
        #expect(phrases.allSatisfy { isInOrder($0.words) })
        #expect(abs(phrases[1].words[0].start - phrases[1].start) < 0.01)
    }

    @Test func rightToLeftTextIsInTheOrderItIsSung() {
        let line = LyricLine(startMS: 0, text: "מנורה קטנה", words: words([(0, nil, "מנורה "), (700, nil, "קטנה")]))
        #expect(line.sungWords().map(\.place) == [0..<5, 6..<10])
    }

    @Test func theFileWithRealTimesHasAllItsWords() throws {
        let lyrics = try LyricsfileParser.parse(try fixture("two-timings-words.yaml")).lyrics
        for line in lyrics.lines {
            let phrases = splitter.split(line, until: line.start + 5)
            #expect(phrases.flatMap(texts) == line.words.map { $0.text.trimmingCharacters(in: .whitespaces) })
            #expect(phrases.allSatisfy { isInOrder($0.words) && !$0.words.isEmpty })
        }
    }

    @Test func randomLinesLoseNoWord() {
        var dice = SystemRandomNumberGenerator()
        let vocabulary = ["a", "the", "river,", "copper", "windows", "harbour.", "静かな", "🪁", "velvet", "station"]
        for _ in 0..<2000 {
            let texts = (0..<Int.random(in: 2...25, using: &dice)).map { _ in vocabulary.randomElement(using: &dice)! }
            var time = 10_000
            let words = texts.map { text in
                time += Int.random(in: -50...600, using: &dice)
                return LyricWord(startMS: max(time, 0), endMS: Bool.random(using: &dice) ? time + Int.random(in: -100...900, using: &dice) : nil, text: text + " ")
            }
            let line = LyricLine(startMS: 10_000, text: texts.joined(separator: " "), words: words)
            let phrases = splitter.split(line, until: Double(time) / 1000 + 1)
            #expect(phrases.map { self.texts($0).joined() }.joined() == texts.joined())
            #expect(isInOrder(phrases.flatMap { phrase in phrase.words.map { SungWord(place: 0..<0, start: $0.start, end: $0.end) } }))
            #expect(phrases.allSatisfy { isInOrder($0.words) && $0.words.allSatisfy { $0.start >= 10 } })
        }
    }
}
