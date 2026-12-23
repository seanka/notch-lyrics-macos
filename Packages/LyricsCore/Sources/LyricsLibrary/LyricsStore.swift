import Foundation
import LyricsCore

/// What is known about one song. The records are kept whole, so that nothing has to be asked for again when the app
/// learns to show more of them.
public struct SavedSong: Codable, Equatable, Sendable {
    public enum Outcome: String, Codable, Sendable {
        case found, instrumental, notSynced, notFound
    }

    public struct Rejected: Codable, Equatable, Sendable {
        public var recordID: Int
        /// Such as "another version (acoustic)".
        public var reason: String
        /// The same without the details, for counting.
        public var kind: String
    }

    public var track: Track
    /// When LRCLIB was last asked.
    public var checkedAt: Date
    public var outcome: Outcome
    /// How many times in a row there was nothing to show.
    public var misses = 0
    /// The app's own choice, or the record that says "instrumental".
    public var record: LyricsRecord?
    public var source: LyricsVersion.Source?
    public var reasons: [String] = []
    public var doubts: [RecordPicker.Doubt] = []
    /// Every record that could not be used.
    public var rejected: [Rejected] = []
    /// The user's choice, if it is another record than the app's.
    public var preferredRecord: LyricsRecord?
    /// The ID of the user's choice, if LRCLIB did not have it when last asked. The app's own choice is shown until it does.
    public var missingChoice: Int?
}

/// What the user corrected. Kept apart from the lyrics, so that no update can touch it.
public struct Corrections: Codable, Equatable, Sendable {
    public struct Choice: Codable, Equatable, Sendable {
        public var recordID: Int
        public var source: LyricsVersion.Source
        public var fingerprint: String
    }

    public struct Song: Codable, Equatable, Sendable {
        public var choice: Choice?
        /// Fingerprints of the versions the user has already turned down or chosen.
        public var seen: Set<String> = []
        public var isHidden = false
        /// Seconds by which lyrics appear later, by the fingerprint of the version it was made for.
        public var shifts: [String: Double] = [:]

        var isEmpty: Bool { self == Song() }
    }

    /// By Spotify's track ID.
    public var songs: [String: Song] = [:]
    /// Which script the user wants for an artist.
    public var artists: [String: Letters] = [:]
}

/// Reads and writes the files. Lyrics are in one file per song, corrections in a single separate one.
public struct LyricsStore: Sendable {
    public static let defaultFolder = URL.applicationSupportDirectory.appending(path: "NotchLyrics")

    private let lyrics: URL
    private let corrections: URL

    public init(folder: URL) {
        lyrics = folder.appending(path: "lyrics")
        corrections = folder.appending(path: "corrections.json")
    }

    /// Nil if there is no file, or none that can be read. Then the song is simply looked up again.
    public func song(_ trackID: String) -> SavedSong? {
        guard let data = try? Data(contentsOf: file(for: trackID)),
              let song = try? Self.decoder.decode(SavedSong.self, from: data), song.track.id == trackID else { return nil }
        return song
    }

    public func save(_ song: SavedSong) throws {
        try FileManager.default.createDirectory(at: lyrics, withIntermediateDirectories: true)
        try Self.encoder.encode(song).write(to: file(for: song.track.id), options: .atomic)
    }

    public func allSongs() -> [SavedSong] {
        files().compactMap { try? Self.decoder.decode(SavedSong.self, from: Data(contentsOf: $0)) }
            .sorted { $0.track.id < $1.track.id }
    }

    public var songCount: Int { files().count }

    public func deleteSongs() throws {
        for file in files() { try FileManager.default.removeItem(at: file) }
    }

    /// Throws if there is a file that cannot be read, because writing over it would lose what the user did.
    public func loadCorrections() throws -> Corrections {
        guard FileManager.default.fileExists(atPath: corrections.path) else { return Corrections() }
        return try Self.decoder.decode(Corrections.self, from: Data(contentsOf: corrections))
    }

    public func save(_ new: Corrections) throws {
        try FileManager.default.createDirectory(at: corrections.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.encoder.encode(new).write(to: corrections, options: .atomic)
    }

    /// Moves a file that cannot be read out of the way, and keeps it.
    public func setAsideCorrections(at date: Date) throws {
        let name = "corrections-unreadable-\(Int(date.timeIntervalSince1970)).json"
        try FileManager.default.moveItem(at: corrections, to: corrections.deletingLastPathComponent().appending(path: name))
    }

    private func files() -> [URL] {
        let all = (try? FileManager.default.contentsOfDirectory(at: lyrics, includingPropertiesForKeys: nil)) ?? []
        return all.filter { $0.pathExtension == "json" }
    }

    /// Spotify's IDs are letters and digits after a colon. Anything else must not become a path.
    private func file(for trackID: String) -> URL {
        let name = trackID.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" }
        return lyrics.appending(path: String(name) + ".json")
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
