import Foundation
import LyricsCore
@testable import LyricsLibrary

/// Stands in for LRCLIB and writes down what it was asked.
final class FakeWeb: @unchecked Sendable {
    struct Asked: Equatable {
        var path: String
        var query: [String: String]
    }

    private let lock = NSLock()
    private var _asked: [Asked] = []
    private var _atOnce = 0
    private var _mostAtOnce = 0
    private var _times: [ContinuousClock.Instant] = []
    private var _headers: [[String: String]] = []

    var exact: [LyricsRecord] = []
    var found: [LyricsRecord] = []
    /// Thrown instead of an answer, as without a network.
    var error: (any Error)?
    /// Sent before the real answers.
    var busyAnswers: [(status: Int, retryAfter: String?)] = []
    var takes = Duration.zero

    var asked: [Asked] { lock.withLock { _asked } }
    var paths: [String] { asked.map(\.path) }
    var mostAtOnce: Int { lock.withLock { _mostAtOnce } }
    var times: [ContinuousClock.Instant] { lock.withLock { _times } }
    var headers: [[String: String]] { lock.withLock { _headers } }

    func web(pause: Duration = .milliseconds(1)) -> LRCLIB {
        LRCLIB(version: "1.2", pause: pause) { request in try await self.answer(request) }
    }

    private func answer(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let parts = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
        let query = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        let path = String(parts.path.dropFirst("/api/".count))
        let busy = lock.withLock {
            _asked.append(Asked(path: path, query: query))
            _times.append(.now)
            _headers.append(request.allHTTPHeaderFields ?? [:])
            _atOnce += 1
            _mostAtOnce = max(_mostAtOnce, _atOnce)
            return busyAnswers.isEmpty ? nil : busyAnswers.removeFirst()
        }
        defer { lock.withLock { _atOnce -= 1 } }
        if takes > .zero { try await Task.sleep(for: takes) }
        if let error { throw error }

        func reply(_ status: Int, _ body: Data = Data(), _ headers: [String: String] = [:]) -> (Data, HTTPURLResponse) {
            (body, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!)
        }
        if let busy { return reply(busy.status, Data(), busy.retryAfter.map { ["Retry-After": $0] } ?? [:]) }
        if path == "search" { return reply(200, try JSONEncoder().encode(found)) }
        let record = path == "get"
            ? exact.first { $0.trackName == query["track_name"] }
            : (exact + found).first { "get/\($0.id)" == path }
        return try record.map { reply(200, try JSONEncoder().encode($0)) } ?? reply(404)
    }
}

/// A date that tests can move.
final class Calendar: @unchecked Sendable {
    private let lock = NSLock()
    private var date = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { lock.withLock { date } }
    func pass(days: Double) { lock.withLock { date += days * 86_400 } }
}

/// Everything around one service. The files go to a new temporary folder.
final class Bench: Sendable {
    let web = FakeWeb()
    let calendar = Calendar()
    let folder = URL.temporaryDirectory.appending(path: "NotchLyricsTests/\(UUID().uuidString)")
    let service: LyricsService

    init(startsAfter: Duration = .milliseconds(1), retries: [Duration] = [.milliseconds(5)]) {
        service = Self.service(web, calendar, folder, startsAfter, retries)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    var store: LyricsStore { LyricsStore(folder: folder) }

    /// As after quitting and opening the app again.
    func relaunched(with web: FakeWeb? = nil) -> LyricsService {
        Self.service(web ?? self.web, calendar, folder, .milliseconds(1), [.milliseconds(5)])
    }

    private static func service(_ web: FakeWeb, _ calendar: Calendar, _ folder: URL, _ startsAfter: Duration, _ retries: [Duration]) -> LyricsService {
        var pace = LyricsService.Pace()
        pace.startsAfter = startsAfter
        pace.retries = retries
        return LyricsService(store: LyricsStore(folder: folder), web: web.web(), pace: pace, now: { calendar.now })
    }

    /// Plays a song until there is an answer, and returns everything that was reported.
    @discardableResult
    static func play(_ track: Track, on service: LyricsService) async -> [LyricsNews] {
        let news = Reports()
        await service.follow(track.id, details: { track }, report: { news.add($0) })
        return news.all
    }

    @discardableResult
    func play(_ track: Track) async -> [LyricsNews] { await Self.play(track, on: service) }
}

final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func with<Result>(_ work: (inout Value) -> Result) -> Result { lock.withLock { work(&value) } }
}

final class Reports: @unchecked Sendable {
    private let lock = NSLock()
    private var news: [LyricsNews] = []
    func add(_ new: LyricsNews) { lock.withLock { news.append(new) } }
    var all: [LyricsNews] { lock.withLock { news } }
}

extension [LyricsNews] {
    /// The record IDs, or a word for everything else.
    var summary: [String] {
        map { news in
            switch news {
            case .failed: "failed"
            case .answer(let answer): answer.summary
            }
        }
    }
}

extension LyricsAnswer {
    var summary: String {
        switch content {
        case .found(let lyrics): "\(lyrics.version.recordID) \(lyrics.version.source.rawValue)"
        case .instrumental: "instrumental"
        case .notSynced: "not synced"
        case .notFound: "not found"
        case .hiddenByUser: "hidden"
        case .lookupsOff: "off"
        }
    }

    var found: FoundLyrics? {
        if case .found(let lyrics) = content { lyrics } else { nil }
    }
}

/// Invented words with real-looking times.
enum Song {
    static let words = ["paper boats along the river", "seven little lamps", "quiet now", "orange window", "under the station", "slow green morning"]
    static let japanese = ["紙の舟が川を行く", "七つの小さな灯り", "静かに", "橙色の窓", "駅の下で", "緑の朝"]

    static func track(_ number: Int = 1, title: String? = nil, artist: String = "Lamp") -> Track {
        Track(id: "spotify:track:\(number)", title: title ?? "Quiet Lamp \(number)", artist: artist, album: "Boats", durationMS: 200_000)
    }

    static func lrc(from first: Int, _ texts: [String] = words) -> String {
        texts.enumerated().map { "[\(String(format: "%02d:%02d", (first + $0 * 20) / 60, (first + $0 * 20) % 60)).00] \($1)" }.joined(separator: "\n")
    }

    static func document(from first: Int, _ texts: [String] = words) -> String {
        "version: '1.0'\nlines:\n" + texts.enumerated().map { index, text in
            let start = (first + index * 20) * 1000
            return "- text: '\(text)'\n  start_ms: \(start)\n  words:\n  - text: '\(text)'\n    start_ms: \(start)\n    end_ms: \(start + 900)\n"
        }.joined()
    }

    static func record(_ id: Int, for track: Track = track(), album: String = "Boats", lines: Int? = nil, words: Int? = nil, texts: [String] = words) -> LyricsRecord {
        LyricsRecord(id: id, trackName: track.title, artistName: track.artist, albumName: album, duration: 200, plainLyrics: "invented",
                     syncedLyrics: lines.map { lrc(from: $0, texts) }, lyricsfile: words.map { document(from: $0, texts) })
    }
}

extension LyricsService {
    /// One press of a button, as the app does it: worked out from what is shown, then saved.
    @discardableResult
    func shift(_ trackID: String, by seconds: Double) -> Double? {
        guard let found = known(trackID)?.answer.found else { return nil }
        let shift = TimingStep.move(found.shift, by: seconds, upTo: TimingStep.farthestInSong)
        setShift(shift, for: found.version, of: trackID)
        return shift
    }
}
