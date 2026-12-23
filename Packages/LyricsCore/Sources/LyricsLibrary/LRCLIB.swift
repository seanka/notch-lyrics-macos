import Foundation
import LyricsCore

/// Talks to LRCLIB, one request at a time, and as slowly as it asks for.
public actor LRCLIB {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    public enum Failure: Error, Equatable {
        /// LRCLIB asked to wait this many seconds.
        case busy(seconds: Double)
        case unexpectedAnswer(status: Int)
        /// The user turned looking up off.
        case notAllowed
        /// Another song is playing by now, so there is no reason to ask.
        case notNeeded
    }

    private static let longestSilentWait = 2.0
    /// In bytes. Twenty records with a time for every word are far below it.
    static let longestAnswer = 5_000_000

    /// Thrown by a transport that gave up on an answer without end.
    struct TooLong: Error {}

    private let agent: String
    private let transport: Transport
    private let pause: Duration
    private var isAllowed = true
    private var latest: Task<Void, Never>?
    private var notBefore = ContinuousClock.now

    /// `version` is what LRCLIB is told about the app, besides its name. `pause` is the least time between two requests.
    /// LRCLIB asks for 200 to 500 ms.
    public init(version: String = "dev", pause: Duration = .milliseconds(300), transport: @escaping Transport = LRCLIB.overTheNetwork()) {
        agent = "NotchLyrics/\(version)"
        self.pause = pause
        self.transport = transport
    }

    public static func overTheNetwork() -> Transport {
        let session = URLSession(configuration: .ephemeral)
        return { request in
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return (try await read(bytes), http)
        }
    }

    /// Stops as soon as there is too much of it.
    static func read(_ bytes: some AsyncSequence<UInt8, any Error>) async throws -> Data {
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count > longestAnswer { throw TooLong() }
        }
        return data
    }

    public func allow(_ allowed: Bool) {
        isAllowed = allowed
    }

    // MARK: Questions

    /// The record with this title, artist, album and length, give or take 2 seconds. Nil if there is none.
    func record(for track: Track, isNeeded: @escaping @Sendable () async -> Bool = { true }) async throws -> LyricsRecord? {
        try await ask("get", [
            "track_name": track.title, "artist_name": track.artist, "album_name": track.album,
            "duration": String(Int((Double(track.durationMS) / 1000).rounded())),
        ], isNeeded).map { try JSONDecoder().decode(LyricsRecord.self, from: $0) }
    }

    func record(id: Int, isNeeded: @escaping @Sendable () async -> Bool = { true }) async throws -> LyricsRecord? {
        try await ask("get/\(id)", [:], isNeeded).map { try JSONDecoder().decode(LyricsRecord.self, from: $0) }
    }

    /// At most 20 records, in no useful order.
    func search(title: String, artist: String, isNeeded: @escaping @Sendable () async -> Bool = { true }) async throws -> [LyricsRecord] {
        guard let data = try await ask("search", ["track_name": title, "artist_name": artist], isNeeded) else { return [] }
        // One damaged record must not cost the others.
        return try JSONDecoder().decode([Readable].self, from: data).compactMap(\.record)
    }

    private struct Readable: Decodable {
        var record: LyricsRecord?
        init(from decoder: any Decoder) throws { record = try? LyricsRecord(from: decoder) }
    }

    // MARK: Requests

    private func ask(_ path: String, _ query: [String: String], _ isNeeded: @escaping @Sendable () async -> Bool) async throws -> Data? {
        let previous = latest
        // Not cancelled together with the caller: once a request is out, its answer is worth keeping.
        let task = Task {
            await previous?.value
            return try await self.send(Self.request(path, query, agent: self.agent), isNeeded)
        }
        latest = Task { _ = await task.result }
        return try await task.value
    }

    private func send(_ request: URLRequest, _ isNeeded: @Sendable () async -> Bool) async throws -> Data? {
        // A short pause is waited out here. During a long one, the caller should know why nothing happens.
        let wait = (notBefore - .now) / .seconds(1)
        if wait > Self.longestSilentWait { throw Failure.busy(seconds: wait) }
        try await Task.sleep(until: notBefore, tolerance: .zero)
        // Asked at the last moment, because both can change during the wait.
        guard await isNeeded() else { throw Failure.notNeeded }
        guard isAllowed else { throw Failure.notAllowed }

        defer { notBefore = max(notBefore, .now + pause) }
        let data: Data, response: HTTPURLResponse
        do {
            (data, response) = try await transport(request)
        } catch is TooLong {
            // As good as no answer, and asking again would not help.
            return nil
        }
        switch response.statusCode {
        case 200:
            return data
        case 404, 400:
            // 400 means that it cannot answer this at all, such as for a track of more than an hour. Asking again
            // would not help.
            return nil
        case 429, 503:
            // LRCLIB asks for up to 30% on top, so that not everyone returns at the same moment.
            let seconds = Self.wait(in: response) * Double.random(in: 1...1.3)
            notBefore = .now + .seconds(seconds)
            throw Failure.busy(seconds: seconds)
        default:
            throw Failure.unexpectedAnswer(status: response.statusCode)
        }
    }

    static func wait(in response: HTTPURLResponse) -> Double {
        // "nan" is a number to Swift, and waiting that long would crash.
        guard let seconds = response.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init), seconds.isFinite else { return 5 }
        return min(max(seconds, 1), 86_400)
    }

    static func request(_ path: String, _ query: [String: String], agent: String) -> URLRequest {
        var components = URLComponents(string: "https://lrclib.net/api/\(path)")!
        if !query.isEmpty {
            components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            // Servers read a plus sign as a space, and URLComponents leaves it alone.
            components.percentEncodedQuery = components.percentEncodedQuery?.replacing("+", with: "%2B")
        }
        var request = URLRequest(url: components.url!, timeoutInterval: 15)
        // App name and version only.
        request.setValue(agent, forHTTPHeaderField: "User-Agent")
        return request
    }
}
