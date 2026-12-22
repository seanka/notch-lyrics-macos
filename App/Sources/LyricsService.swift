import Foundation
import LyricsCore

nonisolated struct FoundLyrics: Sendable {
    var recordID: Int
    var lyrics: SyncedLyrics
    /// The record holds two timings that disagree.
    var isUnsure: Bool
}

nonisolated enum LyricsAnswer: Sendable {
    case found(FoundLyrics)
    case instrumental
    case notSynced
    case notFound
}

/// Looks lyrics up at LRCLIB, one request at a time.
actor LyricsService {
    struct UnexpectedAnswer: Error {
        var status: Int
    }

    private struct Record: Decodable {
        var id: Int
        var instrumental: Bool?
        var syncedLyrics: String?
        var lyricsfile: String?
    }

    private let session: URLSession
    /// Kept until the app quits, so that a song played twice is asked for once.
    private var answers: [String: LyricsAnswer] = [:]
    private var running: [String: Task<LyricsAnswer, any Error>] = [:]
    private var latest: Task<LyricsAnswer, any Error>?

    init(session: URLSession = URLSession(configuration: .ephemeral)) {
        self.session = session
    }

    func knownAnswer(for trackID: String) -> LyricsAnswer? {
        answers[trackID]
    }

    /// Finishes even if the caller has lost interest, so that the answer is there when the song comes back.
    func answer(for track: Track) async throws -> LyricsAnswer {
        if let answer = answers[track.id] { return answer }
        if let task = running[track.id] { return try await task.value }

        let previous = latest
        let task = Task {
            _ = await previous?.result
            return try await self.ask(for: track)
        }
        running[track.id] = task
        latest = task
        defer { running[track.id] = nil }
        let answer = try await task.value
        answers[track.id] = answer
        return answer
    }

    // MARK: Requests

    private func ask(for track: Track) async throws -> LyricsAnswer {
        for attempt in 1...3 {
            // LRCLIB asks for a short delay between requests.
            try await Task.sleep(for: .milliseconds(300))
            let (data, response) = try await session.data(for: Self.request(for: track))
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            switch http.statusCode {
            case 200:
                return try Self.read(data)
            case 404:
                return .notFound
            case 429, 503:
                guard attempt < 3 else { throw UnexpectedAnswer(status: http.statusCode) }
                // It says how long to wait, and asks for a little randomness on top.
                let seconds = http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 5
                try await Task.sleep(for: .seconds(seconds * Double.random(in: 1...1.3)))
            default:
                throw UnexpectedAnswer(status: http.statusCode)
            }
        }
        throw URLError(.badServerResponse)
    }

    static func request(for track: Track) -> URLRequest {
        var components = URLComponents(string: "https://lrclib.net/api/get")!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist),
            URLQueryItem(name: "album_name", value: track.album),
            URLQueryItem(name: "duration", value: String(Int((Double(track.durationMS) / 1000).rounded()))),
        ]
        // Servers read a plus sign as a space, and URLComponents leaves it alone.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacing("+", with: "%2B")
        var request = URLRequest(url: components.url!, timeoutInterval: 15)
        // App name and version only.
        request.setValue("NotchLyrics/0.1", forHTTPHeaderField: "User-Agent")
        return request
    }

    static func read(_ data: Data) throws -> LyricsAnswer {
        let record = try JSONDecoder().decode(Record.self, from: data)
        if record.instrumental == true { return .instrumental }
        // Most records have only one of the two, and some files break the rules of their format.
        let lines = record.syncedLyrics.map(LRCParser.parse)
        let document = record.lyricsfile.flatMap { try? LyricsfileParser.parse($0) }
        guard let choice = TimingPicker.pick(lines: lines, document: document?.lyrics) else { return .notSynced }
        return .found(FoundLyrics(recordID: record.id, lyrics: choice.lyrics, isUnsure: choice.isUnsure))
    }
}
