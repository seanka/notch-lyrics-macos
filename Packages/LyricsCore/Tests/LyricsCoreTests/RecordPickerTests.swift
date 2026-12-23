import Foundation
import Testing
@testable import LyricsCore

/// Records with invented text. Lengths and times are those of real records where a test names one.
enum Records {
    static let words = ["paper boats along the copper river", "seven little lamps", "quiet now", "orange window",
                        "under the velvet station", "slow green morning", "nobody counts the stairs", "salt on the piano"]
    static let japanese = ["紙の舟が川を行く", "七つの小さな灯り", "静かに", "橙色の窓", "駅の下で", "緑の朝", "階段を数えない", "ピアノの塩"]
    static let romaji = ["kami no fune ga kawa wo iku", "nanatsu no chiisana akari", "shizuka ni", "daidaiiro no mado",
                         "eki no shita de", "midori no asa", "kaidan wo kazoenai", "piano no shio"]

    static func lrc(_ texts: [String] = words, from first: Double, every step: Double = 20) -> String {
        texts.enumerated().map { index, text in
            let time = first + Double(index) * step
            return String(format: "[%02d:%05.2f] %@", Int(time) / 60, time.truncatingRemainder(dividingBy: 60), text)
        }.joined(separator: "\n")
    }

    /// With a time for every word.
    static func document(_ texts: [String] = words, from first: Double, every step: Double = 20) -> String {
        var yaml = "version: '1.0'\nmetadata:\n  title: Invented\nlines:\n"
        for (index, text) in texts.enumerated() {
            let start = Int(((first + Double(index) * step) * 1000).rounded())
            yaml += "- text: '\(text)'\n  start_ms: \(start)\n  end_ms: \(start + 3000)\n  words:\n"
            for (place, word) in text.split(separator: " ").enumerated() {
                yaml += "  - text: '\(word) '\n    start_ms: \(start + place * 100)\n    end_ms: \(start + place * 100 + 90)\n"
            }
        }
        return yaml
    }

    static func make(_ id: Int, _ title: String = "Love Story", _ artist: String = "Taylor Swift", album: String? = "Fearless",
                     length: Double? = 235, lines: String? = nil, words: String? = nil) -> LyricsRecord {
        LyricsRecord(id: id, trackName: title, artistName: artist, albumName: album, duration: length,
                     plainLyrics: "invented", syncedLyrics: lines, lyricsfile: words)
    }

    static func instrumental(_ id: Int, _ title: String, _ artist: String, album: String, length: Double) -> LyricsRecord {
        LyricsRecord(id: id, trackName: title, artistName: artist, albumName: album, duration: length, instrumental: true)
    }

    static func track(_ title: String = "Love Story", _ artist: String = "Taylor Swift", album: String = "Fearless", length: Double = 236.3) -> Track {
        Track(id: "spotify:track:\(title)", title: title, artist: artist, album: album, durationMS: Int((length * 1000).rounded()))
    }
}

struct RecordPickerTests {
    private func rejection(_ record: LyricsRecord, for track: Track = Records.track()) -> RecordPicker.Rejection? {
        RecordPicker(track: track).pick(from: [record]).verdicts[0].rejection
    }

    private func found(_ track: Track, _ records: [LyricsRecord], letters: Letters? = nil) -> RecordPicker.Choice? {
        // The order in which the server sends records must never matter.
        let picker = RecordPicker(track: track, preferredLetters: letters)
        let outcome = picker.pick(from: records).outcome
        #expect(picker.pick(from: records.reversed()).outcome == outcome)
        if case .found(let choice) = outcome { return choice }
        return nil
    }

    private let good = Records.lrc(from: 17.44)

    // MARK: Rules for one record

    @Test func aRecordThatFits() {
        #expect(rejection(Records.make(1, lines: good)) == nil)
    }

    @Test(arguments: [(-4.1, false), (-3.9, true), (-2, true), (-1.9, true), (0, true), (1.9, true), (3.9, true), (4.1, false), (120, false)])
    func length(difference: Double, fits: Bool) {
        let record = Records.make(1, length: 236.3 + difference, lines: good)
        #expect((rejection(record) == nil) == fits)
    }

    @Test func twoToFourSecondsOffNeedsTheExactArtist() {
        let far = Records.make(1, "Love Story", "Taylor Swift & Paper Boat", length: 239.5, lines: good)
        #expect(rejection(far) == .otherLength(239.5 - 236.3))
        let near = Records.make(1, "Love Story", "Taylor Swift & Paper Boat", length: 236, lines: good)
        #expect(rejection(near) == nil)
    }

    @Test func aRecordWithoutALengthIsRejected() {
        #expect(rejection(Records.make(1, length: nil, lines: good)) == .noLength)
    }

    @Test func otherTitleArtistOrVersion() {
        #expect(rejection(Records.make(1, "Love Song", lines: good)) == .otherTitle)
        #expect(rejection(Records.make(1, "Love Story", "Paper Boat", lines: good)) == .otherArtist)
        #expect(rejection(Records.make(1, "Love Story (Taylor’s Version)", lines: good)) == .otherVersion("taylors"))
        #expect(rejection(Records.make(1, lines: good), for: Records.track("Love Story (Taylor’s Version)")) == .otherVersion(""))
    }

    @Test func otherGuestsMeanAnotherVersion() {
        let track = Records.track("Quiet Lamp (feat. Paper Boat)", "Lamp")
        #expect(rejection(Records.make(1, "Quiet Lamp (feat. Copper River)", "Lamp", lines: good), for: track) == .otherVersion("other guests"))
        #expect(rejection(Records.make(1, "Quiet Lamp (ft. Copper River & Paper Boat)", "Lamp", lines: good), for: track) == nil)
        #expect(rejection(Records.make(1, "Quiet Lamp", "Lamp", lines: good), for: track) == nil)
    }

    /// Record 7045672 is a tour recording with the plain title.
    @Test func theAlbumCanGiveAVersionAway() {
        #expect(rejection(Records.make(1, album: "Taylor Swift: The Eras Tour", lines: good)) == .otherVersion("tour"))
        let live = Records.track(album: "Live at the Copper River")
        #expect(rejection(Records.make(1, lines: good), for: live) == .otherVersion(""))
        #expect(rejection(Records.make(1, album: "Live At The Copper River", lines: good), for: live) == nil)
        // The title settles it, whatever the album is called.
        #expect(rejection(Records.make(1, "Love Story (Live)", album: "Best of", lines: good), for: Records.track("Love Story - Live", album: "Live!")) == nil)
        // A song on an album of remixes can still be the original.
        #expect(rejection(Records.make(1, lines: good), for: Records.track(album: "Love Story (Remixes)")) == nil)
        #expect(rejection(Records.make(1, album: "Love Story (Remixes)", lines: good)) == .otherVersion("remixes"))
    }

    @Test func fewerThanFiveLines() {
        #expect(rejection(Records.make(1, lines: Records.lrc(Array(Records.words.prefix(4)), from: 10))) == .tooFewLines(4))
        #expect(rejection(Records.make(1, lines: Records.lrc(Array(Records.words.prefix(5)), from: 10))) == nil)
    }

    @Test func linesAfterTheEndOfTheSong() {
        // Eight lines, so the last one starts 140 s after the first.
        #expect(rejection(Records.make(1, lines: Records.lrc(from: 98.4))) == .goesOnAfterTheSong(238.4 - 236.3))
        #expect(rejection(Records.make(1, lines: Records.lrc(from: 98.2))) == nil)
    }

    @Test func ifOneTimingBreaksARuleTheOtherIsUsed() throws {
        let record = Records.make(1, lines: Records.lrc(from: 17), words: Records.document(from: 150))
        let choice = try #require(found(Records.track(), [record]))
        #expect(choice.version.source == .lines)
        #expect(!choice.isUnsure)
    }

    @Test func plainTextIsNotShown() {
        let result = RecordPicker(track: Records.track()).pick(from: [Records.make(1)])
        #expect(result.outcome == .notSynced)
        #expect(result.verdicts[0].rejection == .noTimes)
        var empty = Records.make(1)
        empty.plainLyrics = nil
        #expect(RecordPicker(track: Records.track()).pick(from: [empty]).outcome == .notFound)
        #expect(RecordPicker(track: Records.track()).pick(from: []).outcome == .notFound)
    }

    // MARK: Several records

    /// The 236.3 s "Love Story": the user preferred the word timing of the 235 s record 8202 to that of 39612131.
    @Test func aCloserLengthDoesNotWin() throws {
        let choice = try #require(found(Records.track(), [
            Records.make(8202, lines: Records.lrc(from: 17.44), words: Records.document(from: 16.29)),
            Records.make(39612131, album: "(2008) Fearless", length: 236, lines: Records.lrc(from: 17.44), words: Records.document(from: 15.86)),
        ]))
        #expect(choice.record.id == 8202)
        #expect(choice.version.lyrics.lines[0].start == 16.29)
        #expect(choice.version.lyrics.timing == .words)
        #expect(choice.isUnsure)
        #expect(choice.doubts.contains(.timingsDiffer))
    }

    /// The film version of "The Winner Takes It All" was only on record 3.1 s longer.
    @Test func aLongerRecordIsUsedOnlyIfNothingIsCloser() throws {
        let track = Records.track("The Winner Takes It All - From \"Mamma Mia!\"", "Meryl Streep", album: "Mamma Mia!", length: 294.9)
        let far = Records.make(1, "The Winner Takes It All", "Meryl Streep", album: "Mamma Mia!", length: 298, lines: Records.lrc(from: 32.18))
        let choice = try #require(found(track, [far]))
        #expect(choice.doubts.contains(.lengthIsOff))

        let near = Records.make(2, "The Winner Takes It All", "Meryl Streep", album: "Hits", length: 295, lines: Records.lrc(from: 29))
        #expect(found(track, [far, near])?.record.id == 2)
        let verdicts = RecordPicker(track: track).pick(from: [far, near]).verdicts
        #expect(verdicts[0].rejection == .closerOneExists(298 - 294.9))

        // A closer record that breaks a rule does not count.
        let junk = Records.make(3, "The Winner Takes It All", "Meryl Streep", length: 295, lines: Records.lrc(["one", "two"], from: 1))
        #expect(found(track, [far, junk])?.record.id == 1)
    }

    @Test func wordTimesThenAlbumThenAgreement() {
        let track = Records.track()
        let linesOnly = Records.make(1, lines: Records.lrc(from: 16.3))
        let withWords = Records.make(2, album: "Hits", words: Records.document(from: 16.29))
        #expect(found(track, [linesOnly, withWords])?.record.id == 2)

        let otherAlbum = Records.make(1, album: "Hits", lines: Records.lrc(from: 16.3))
        let sameAlbum = Records.make(2, lines: Records.lrc(from: 19))
        #expect(found(track, [otherAlbum, sameAlbum])?.record.id == 2)

        // Three copies of one file are one opinion. Two different files that agree are two.
        let copies = (1...3).map { Records.make($0, album: "Copy \($0)", lines: Records.lrc(from: 17.44)) }
        let agreeing = [Records.make(11, album: "A", lines: Records.lrc(from: 16.2)), Records.make(12, album: "B", lines: Records.lrc(from: 16.25))]
        #expect(found(track, copies + agreeing)?.record.id == 11)
    }

    @Test func endingsOfAnAlbumDoNotMatter() {
        let track = Records.track("Satu Bulan", "Bernadya", album: "Terlintas", length: 200.5)
        #expect(found(track, [
            Records.make(1, "Satu Bulan", "Bernadya", album: "Hits", length: 200, lines: Records.lrc(from: 7.8)),
            Records.make(6632690, "Satu Bulan", "Bernadya", album: "Terlintas - EP", length: 200, lines: Records.lrc(from: 0.72)),
        ])?.record.id == 6632690)
    }

    /// "Despacito" and its remix are 0.5 s apart. "Die With A Smile" and its acoustic version have the same length.
    @Test(arguments: [("Despacito", "Remix", 229.4), ("Die With A Smile", "Acoustic", 251.7)])
    func versionsAreNeverMixed(title: String, version: String, length: Double) {
        let original = Records.make(1, title, length: length, lines: Records.lrc(from: 5.43))
        let other = Records.make(2, "\(title) (\(version))", length: length, lines: Records.lrc(from: 9.43))
        let hidden = Records.make(3, title, album: "\(title) (\(version)) - Single", length: length, words: Records.document(from: 9.43))
        #expect(found(Records.track(title, length: length), [original, other, hidden])?.record.id == 1)
        #expect(found(Records.track("\(title) - \(version)", length: length), [original, other, hidden])?.record.id == 2)
        #expect(found(Records.track("\(title) - \(version)", length: length), [original, hidden]) == nil)
    }

    // MARK: Scripts

    private var idols: [LyricsRecord] {
        [Records.make(2290905, "Idol", "YOASOBI", album: "Idol", length: 213, lines: Records.lrc(from: 0.58), words: Records.document(from: 0.55)),
         Records.make(9085062, "Idol", "YOASOBI", album: "", length: 213, lines: Records.lrc(Records.japanese, from: 0.61), words: Records.document(from: 0.55)),
         Records.make(6279377, "Idol", "YOASOBI", album: "null", length: 213, lines: Records.lrc(Records.romaji, from: 0.57))]
    }

    @Test func theOriginalScriptWins() throws {
        let track = Records.track("アイドル", "YOASOBI", album: "アイドル", length: 213.2)
        // Record 2116394 alternates Japanese with Latin letters.
        let mixed = zip(Records.japanese, Records.romaji).flatMap { [$0, $1] }
        let choice = try #require(found(track, [
            Records.make(1, "アイドル", "YOASOBI", album: "アイドル", length: 213, words: Records.document(from: 0.55)),
            Records.make(2116394, "アイドル", "YOASOBI", album: "アイドル", length: 213, lines: Records.lrc(mixed, from: 0.87, every: 10)),
            Records.make(3, "アイドル", "YOASOBI", album: "Hits", length: 213, lines: Records.lrc(Records.japanese, from: 0.61)),
        ]))
        #expect(choice.record.id == 3)
        #expect(choice.reasons.contains("in the original script"))
    }

    @Test func wordTimesInTheWrongLanguageAreNotUsed() throws {
        let choice = try #require(found(Records.track("アイドル", "YOASOBI", length: 213.2), [
            Records.make(1, "アイドル", "YOASOBI", length: 213, lines: Records.lrc(Records.japanese, from: 0.61), words: Records.document(from: 0.55)),
        ]))
        #expect(choice.version.letters == .other)
        #expect(choice.version.lyrics.timing == .lines)
    }

    @Test func whatTheUserChoseForTheArtistCounts() {
        let track = Records.track("Idol", "YOASOBI", album: "Idol", length: 213.2)
        #expect(found(track, idols)?.record.id == 2290905)
        #expect(found(track, idols)?.doubts.contains(.maybeOtherLetters) == true)
        #expect(found(track, idols, letters: .other)?.record.id == 9085062)
        let japaneseTitle = Records.track("アイドル", "YOASOBI", length: 213.2)
        let records = [Records.make(1, "アイドル", "YOASOBI", length: 213, lines: Records.lrc(Records.japanese, from: 1)),
                       Records.make(2, "アイドル", "YOASOBI", length: 213, lines: Records.lrc(Records.romaji, from: 1))]
        #expect(found(japaneseTitle, records)?.record.id == 1)
        #expect(found(japaneseTitle, records, letters: .latin)?.record.id == 2)
    }

    // MARK: Instrumentals

    /// The words of a sung version of "Take Five" are filed under the instrumental, copied with 10 different lengths.
    @Test func wordsFiledUnderAnInstrumental() {
        let track = Records.track("Take Five", "The Dave Brubeck Quartet", album: "Time Out", length: 328.8)
        let copies = [(30415150, 327.0), (30629006, 328), (29946936, 327)].map {
            Records.make($0.0, "Take Five", "The Dave Brubeck Quartet", album: "Copy \($0.0)", length: $0.1, lines: Records.lrc(from: 5.32, every: 15))
        }
        let instrumental = Records.instrumental(9195009, "Take Five", "The Dave Brubeck Quartet", album: "Time Out", length: 324)
        let result = RecordPicker(track: track).pick(from: copies + [instrumental])
        #expect(result.outcome == .instrumental(instrumental))
        #expect(result.verdicts[0].rejection == .instrumental)
    }

    @Test func oneWrongInstrumentalDoesNotHideASong() {
        let wrong = Records.instrumental(9, "Love Story", "Taylor Swift", album: "Fearless", length: 236)
        #expect(found(Records.track(), [wrong, Records.make(1, words: Records.document(from: 16.29))])?.record.id == 1)
        #expect(found(Records.track(), [wrong, Records.make(1, lines: Records.lrc(from: 16.2)), Records.make(2, lines: Records.lrc(from: 16.3))])?.record.id == 1)
    }

    @Test func theInstrumentalOfAnotherVersionSaysNothing() {
        let karaoke = Records.instrumental(9, "Love Story (Karaoke Version)", "Taylor Swift", album: "Fearless", length: 236)
        #expect(found(Records.track(), [karaoke, Records.make(1, lines: good)])?.record.id == 1)
    }

    // MARK: When to search

    @Test func searchesOnlyWhenTheExactAnswerIsNotGoodEnough() {
        let words = Records.document(from: 16.29)
        let picker = RecordPicker(track: Records.track())
        #expect(!picker.needsSearch(after: Records.make(1, words: words)))
        #expect(picker.needsSearch(after: nil))
        #expect(picker.needsSearch(after: Records.make(1, lines: good)))
        #expect(picker.needsSearch(after: Records.make(1)))
        #expect(picker.needsSearch(after: Records.make(1, "Love Story (Live)", words: words)))
        #expect(picker.needsSearch(after: Records.make(1, length: 239, words: words)))
        #expect(!picker.needsSearch(after: Records.instrumental(1, "Love Story", "Taylor Swift", album: "Fearless", length: 236)))
        #expect(RecordPicker(track: Records.track(), preferredLetters: .other).needsSearch(after: Records.make(1, words: words)))
        for track in [Records.track("愛"), Records.track(album: "사랑"), Records.track("Love Story", "タイトル")] {
            let record = Records.make(1, track.title, track.artist, album: track.album, words: words)
            #expect(RecordPicker(track: track).needsSearch(after: record))
        }
    }

    // MARK: "Wrong lyrics"

    /// Presses "Wrong lyrics" until nothing is left.
    private func presses(_ track: Track, _ records: [LyricsRecord]) throws -> [LyricsVersion] {
        let picker = RecordPicker(track: track)
        var shown = [try #require(found(track, records)).version]
        while let next = picker.next(after: shown.last, seen: Set(shown.map(\.fingerprint)), in: records) {
            #expect(!shown.contains { $0.profile.looksLike(next.version.profile) }, "every press has to change something")
            shown.append(next.version)
            guard shown.count < 20 else { break }
        }
        return shown
    }

    @Test func offersTheOtherTimingOfTheSameRecordFirst() throws {
        let track = Records.track("Satu Bulan", "Bernadya", album: "Terlintas", length: 200.5)
        let shown = try presses(track, [
            Records.make(6632690, "Satu Bulan", "Bernadya", album: "Terlintas - EP", length: 200, lines: Records.lrc(from: 7.8), words: Records.document(from: 0.72)),
            // The same words at the same times as the first record.
            Records.make(15202914, "Satu Bulan", "Bernadya", album: "Hits", length: 200, lines: Records.lrc(from: 0.73), words: Records.document(from: 0.72)),
            Records.make(14392509, "Satu Bulan", "Bernadya", album: "Hits", length: 201, lines: Records.lrc(from: 3.89), words: Records.document(from: 3.89)),
        ])
        #expect(shown.map(\.recordID) == [6632690, 6632690, 14392509])
        #expect(shown.map { $0.lyrics.lines[0].start } == [0.72, 7.8, 3.89])
    }

    @Test func onePressLeadsFromEnglishToJapanese() throws {
        let shown = try presses(Records.track("Idol", "YOASOBI", album: "Idol", length: 213.2), idols)
        #expect(shown.map(\.recordID) == [2290905, 9085062, 6279377])
        #expect(shown[1].letters == .other)
    }

    @Test func nothingFromAnotherSongIsOffered() throws {
        let shown = try presses(Records.track(), [
            Records.make(1, lines: good), Records.make(2, "Love Story (Live)", lines: Records.lrc(from: 30)),
            Records.make(3, length: 300, lines: Records.lrc(from: 40)), Records.make(4, "Love Story", "Paper Boat", lines: Records.lrc(from: 50)),
        ])
        #expect(shown.count == 1)
    }

    @Test func reasonsAreInPlainWords() throws {
        let choice = try #require(found(Records.track(), [
            Records.make(1, words: Records.document(from: 16.29)), Records.make(2, album: "Hits", lines: Records.lrc(from: 16.25)),
        ]))
        #expect(choice.reasons == ["same title, artist and version", "same album", "length 1.3 s off", "a time for every word", "1 other timing agrees"])
        #expect(choice.doubts.isEmpty)
        #expect(RecordPicker.Rejection.otherLength(-3.21).text == "3.2 s shorter than the song")
        #expect(RecordPicker.Rejection.otherVersion("acoustic").text == "another version (acoustic)")
    }
}
