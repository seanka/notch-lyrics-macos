import Foundation
import LyricsCore
import Testing
@testable import LyricsLibrary

/// The regression songs of the plan against the real LRCLIB. They need the network and depend on what volunteers
/// changed since, so they run only when asked: LRCLIB_LIVE=1 swift test --filter RegressionTests
///
/// Titles, albums and lengths are those on Spotify's public track pages.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["LRCLIB_LIVE"] == "1"))
struct RegressionTests {
    /// Shared, so that the pause between requests holds across tests.
    private static let web = LRCLIB()

    private static func service() -> LyricsService {
        var pace = LyricsService.Pace()
        pace.startsAfter = .zero
        return LyricsService(store: LyricsStore(folder: URL.temporaryDirectory.appending(path: "NotchLyricsTests/\(UUID().uuidString)")),
                             web: web, pace: pace)
    }

    private struct Shown {
        var what: String
        var record: Int?
        var first: Double?
        var last: Double?
        var lines = 0
        var isUnsure = false
        var hasWords = false
        var letters: Letters?
        var explanation: String?

        init(_ answer: LyricsAnswer) {
            what = answer.summary
            explanation = answer.explanation
            guard let found = answer.found else { return }
            record = found.version.recordID
            first = found.version.lyrics.lines.first?.start
            last = found.version.lyrics.lines.last?.start
            lines = found.version.lyrics.lines.count
            isUnsure = found.isUnsure
            hasWords = found.version.lyrics.timing == .words
            letters = found.version.letters
        }
    }

    private func look(_ title: String, _ artist: String, _ album: String, _ seconds: Double, on service: LyricsService = service()) async throws -> Shown {
        let track = Track(id: "spotify:track:\(title)", title: title, artist: artist, album: album, durationMS: Int(seconds * 1000))
        let news = await Bench.play(track, on: service)
        guard case .answer(let answer) = try #require(news.last) else { throw URLError(.unknown) }
        let shown = Shown(answer)
        print("REGRESSION \(title) | \(album) | \(seconds) s -> \(shown.what), first \(shown.first ?? -1), last \(shown.last ?? -1), "
              + "\(shown.lines) lines, unsure \(shown.isUnsure), \(shown.letters?.rawValue ?? "-"); \(shown.explanation ?? "-")")
        return shown
    }

    @Test func satuBulan() async throws {
        let shown = try await look("Satu Bulan", "Bernadya", "Terlintas", 200.476)
        #expect(shown.hasWords)
        #expect(shown.first == 0.72)
        #expect(shown.isUnsure)
    }

    @Test func hatiHatiDiJalan() async throws {
        let shown = try await look("Hati-Hati di Jalan", "Tulus", "Manusia", 242)
        #expect(shown.hasWords)
        #expect(shown.first == 13.28)
    }

    /// Record 34314975 itself, whose two timings are 18 s apart.
    @Test func hatiHatiRecordWithTwoTimings() async throws {
        let record = try #require(try await Self.web.record(id: 34314975))
        let track = Track(id: "a", title: "Hati-Hati di Jalan", artist: "Tulus", album: "Manusia", durationMS: 242_000)
        guard case .found(let choice) = RecordPicker(track: track).pick(from: [record]).outcome else { throw URLError(.unknown) }
        #expect(choice.version.lyrics.timing == .words)
        #expect(choice.version.lyrics.lines[0].start == 13.28)
        #expect(choice.isUnsure)
    }

    @Test(arguments: [("Love Story", "Fearless", 235.28), ("Love Story", "Fearless", 236.3)])
    func loveStory(title: String, album: String, seconds: Double) async throws {
        let shown = try await look(title, "Taylor Swift", album, seconds)
        #expect(shown.record == 8202)
        #expect(shown.hasWords)
        #expect(shown.first == 16.29)
    }

    @Test func loveStoryTaylorsVersion() async throws {
        let track = try await look("Love Story (Taylor’s Version)", "Taylor Swift", "Fearless (Taylor's Version)", 235.766)
        #expect(track.record != 8202)
        #expect(track.hasWords)
        #expect(abs(try #require(track.first) - 16.2) < 0.1)
    }

    @Test func despacitoAndItsRemix() async throws {
        let original = try await look("Despacito", "Luis Fonsi", "VIDA", 229.36)
        let remix = try await look("Despacito - Remix", "Luis Fonsi", "Despacito Feat. Justin Bieber (Remix)", 228.826)
        // The original starts singing at once, the remix after 9 s.
        #expect(try #require(original.first) < 1)
        #expect(try #require(remix.first) > 9)
    }

    @Test func dieWithASmile() async throws {
        let studio = try await look("Die With A Smile", "Lady Gaga", "Die With A Smile", 251.667)
        let acoustic = try await look("Die With A Smile - Acoustic", "Lady Gaga", "Die With A Smile", 251.667)
        let silent = try await look("Die With A Smile - Instrumental Acoustic", "Lady Gaga", "Die With A Smile (Instrumental Acoustic)", 251.667)
        #expect(studio.record != nil && studio.record != acoustic.record)
        #expect(silent.what == "instrumental")
    }

    @Test(arguments: [("アイドル", 213.233), ("THE BOOK 3", 211.733)])
    func idolWithAJapaneseTitle(album: String, seconds: Double) async throws {
        let shown = try await look("アイドル", "YOASOBI", album, seconds)
        #expect(shown.letters == .other)
        // The pure original, not the one that alternates with Latin letters or the short one.
        #expect((70...90).contains(shown.lines))
    }

    @Test func idolWithAnEnglishTitle() async throws {
        let service = Self.service()
        let shown = try await look("Idol", "YOASOBI", "Idol", 213.233, on: service)
        #expect(shown.letters == .latin)
        let next = Shown(try #require(try await service.nextVersion(for: "spotify:track:Idol")))
        print("REGRESSION Idol after one press -> \(next.what), first \(next.first ?? -1), \(next.lines) lines, \(next.letters?.rawValue ?? "-")")
        #expect(next.letters == .other)
    }

    @Test(arguments: [297.933, 294.9])
    func theWinnerTakesItAll(seconds: Double) async throws {
        let shown = try await look("The Winner Takes It All - From \"Mamma Mia!\"", "Meryl Streep", "Mamma Mia! The Movie Soundtrack", seconds)
        #expect(shown.lines >= 60)
        #expect(abs(try #require(shown.first) - 32.1) < 0.7)
    }

    @Test func rapGod() async throws {
        let shown = try await look("Rap God", "Eminem", "The Marshall Mathers LP2 (Deluxe)", 363.521)
        #expect(shown.hasWords)
        // Until the end of the song, in fewer but longer lines than the record's other timing.
        #expect(shown.lines > 100)
        #expect(try #require(shown.last) > 350)
    }

    @Test(arguments: [324.0, 328.831])
    func takeFive(seconds: Double) async throws {
        #expect(try await look("Take Five", "The Dave Brubeck Quartet", "Time Out", seconds).what == "instrumental")
    }
}
