import Foundation
import LyricsCore

/// One lyrics record with its two timings kept apart.
nonisolated struct LyricsRecord: Sendable {
    var id: Int
    var duration: Double
    /// From the line-timed text.
    var lines: SyncedLyrics
    /// From LRCLIB's word-timed document.
    var words: SyncedLyrics
}

nonisolated enum LRCLIBError: Error {
    case status(Int)
    case unreadable
}

/// Fetches records by ID, one request at a time, and keeps them on this Mac outside the project folder.
actor LRCLIB {
    private struct Payload: Decodable {
        var id: Int
        var duration: Double
        var syncedLyrics: String?
        var lyricsfile: String?
    }

    private let session = URLSession(configuration: .ephemeral)
    private let folder: URL
    /// Each request waits for the one before it.
    private var previous: Task<LyricsRecord, any Error>?

    init(folder: URL) {
        self.folder = folder
    }

    func record(_ id: Int) async throws -> LyricsRecord {
        let waitFor = previous
        let task = Task {
            _ = await waitFor?.result
            return try await self.load(id)
        }
        previous = task
        return try await task.value
    }

    private func load(_ id: Int) async throws -> LyricsRecord {
        let file = folder.appending(path: "\(id).json")
        if let saved = try? Data(contentsOf: file) { return try parse(saved) }

        let data = try await fetch(id)
        let record = try parse(data)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file)
        return record
    }

    private func fetch(_ id: Int) async throws -> Data {
        var request = URLRequest(url: URL(string: "https://lrclib.net/api/get/\(id)")!, timeoutInterval: 15)
        request.setValue("NotchLyricsLab/0.1", forHTTPHeaderField: "User-Agent")

        for attempt in 1...3 {
            try await Task.sleep(for: .milliseconds(300))
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw LRCLIBError.unreadable }
            if http.statusCode == 200 { return data }
            guard http.statusCode == 429 || http.statusCode == 503, attempt < 3 else {
                throw LRCLIBError.status(http.statusCode)
            }
            // LRCLIB says how long to wait, and asks for a little randomness on top.
            let seconds = http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 5
            try await Task.sleep(for: .seconds(seconds * Double.random(in: 1...1.3)))
        }
        throw LRCLIBError.unreadable
    }

    private func parse(_ data: Data) throws -> LyricsRecord {
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        guard let lrc = payload.syncedLyrics, let document = payload.lyricsfile else { throw LRCLIBError.unreadable }
        return LyricsRecord(id: payload.id, duration: payload.duration, lines: LRCParser.parse(lrc),
                            words: try LyricsfileParser.parse(document).lyrics)
    }
}
