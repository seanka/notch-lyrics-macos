/// One entry of LRCLIB, as it was sent. Nothing in it is certain to be right.
public struct LyricsRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var trackName: String?
    public var artistName: String?
    public var albumName: String?
    /// In seconds.
    public var duration: Double?
    public var instrumental: Bool?
    public var plainLyrics: String?
    public var syncedLyrics: String?
    public var lyricsfile: String?

    public init(id: Int, trackName: String?, artistName: String?, albumName: String?, duration: Double?,
                instrumental: Bool? = false, plainLyrics: String? = nil,
                syncedLyrics: String? = nil, lyricsfile: String? = nil) {
        self.id = id
        self.trackName = trackName
        self.artistName = artistName
        self.albumName = albumName
        self.duration = duration
        self.instrumental = instrumental
        self.plainLyrics = plainLyrics
        self.syncedLyrics = syncedLyrics
        self.lyricsfile = lyricsfile
    }

    /// Only the ID has to be there. If LRCLIB changes or damages another field, the rest can still be used.
    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        func read<Value: Decodable>(_ key: CodingKeys) -> Value? { try? fields.decode(Value.self, forKey: key) }
        id = try fields.decode(Int.self, forKey: .id)
        trackName = read(.trackName)
        artistName = read(.artistName)
        albumName = read(.albumName)
        duration = read(.duration)
        instrumental = read(.instrumental)
        plainLyrics = read(.plainLyrics)
        syncedLyrics = read(.syncedLyrics)
        lyricsfile = read(.lyricsfile)
    }
}

/// One of the timings in a record.
public struct LyricsVersion: Equatable, Sendable {
    public enum Source: String, Codable, Sendable {
        /// The record's LRC text.
        case lines
        /// The record's Lyricsfile, which may time every word.
        case document
    }

    public var recordID: Int
    public var source: Source
    public var lyrics: SyncedLyrics
    /// Equal for the same words at the same times, in whichever record. It does not reveal the words.
    public let fingerprint: String
    let profile: LyricsProfile

    public init(recordID: Int, source: Source, lyrics: SyncedLyrics) {
        self.recordID = recordID
        self.source = source
        self.lyrics = lyrics
        profile = LyricsProfile(lyrics)
        fingerprint = profile.fingerprint
    }

    public static func == (a: Self, b: Self) -> Bool {
        a.recordID == b.recordID && a.source == b.source && a.lyrics == b.lyrics
    }

    public var letters: Letters { profile.shareOfOtherLetters < 0.1 ? .latin : .other }
}

/// What is needed to compare two sets of lyrics, worked out once.
struct LyricsProfile: Sendable {
    let words: [String: Int]
    let wordCount: Int
    /// Start times in seconds of the lines that occur only once.
    let starts: [String: Double]
    let firstStart: Double?
    let shareOfOtherLetters: Double
    let fingerprint: String

    init(_ lyrics: SyncedLyrics) {
        let lines = lyrics.lines.map { (start: $0.start, tokens: Self.tokens($0.text)) }
        words = lines.reduce(into: [:]) { counts, line in line.tokens.forEach { counts[$0, default: 0] += 1 } }
        wordCount = words.values.reduce(0, +)
        starts = Dictionary(grouping: lines) { $0.tokens.joined(separator: " ") }
            .compactMapValues { $0.count == 1 ? $0[0].start : nil }
        firstStart = lines.first?.start
        shareOfOtherLetters = Letters.shareOfOther(in: lyrics.lines.map(\.text).joined(separator: " "))
        // LRC knows hundredths of a second and Lyricsfiles thousandths.
        fingerprint = Self.hash(lines.map { "\(Int(($0.start * 100).rounded())) \($0.tokens.joined(separator: " "))" })
    }

    /// How much of the text is the same, from 0 to 1, whatever the line breaks.
    func overlap(_ other: Self) -> Double {
        guard wordCount + other.wordCount > 0 else { return 0 }
        let common = words.reduce(0) { $0 + min($1.value, other.words[$1.key] ?? 0) }
        return 2 * Double(common) / Double(wordCount + other.wordCount)
    }

    /// Seconds between the same line in both, sorted.
    private func differences(_ other: Self) -> [Double] {
        starts.compactMap { text, start in other.starts[text].map { abs($0 - start) } }.sorted()
    }

    /// The typical number of seconds between the same line in both, judged by lines that occur only once.
    func difference(_ other: Self) -> Double {
        let all = differences(other)
        if !all.isEmpty { return all[all.count / 2] }
        guard let firstStart, let start = other.firstStart else { return 0 }
        return abs(firstStart - start)
    }

    /// Nobody would notice if one replaced the other.
    func looksLike(_ other: Self) -> Bool {
        if fingerprint == other.fingerprint { return true }
        guard overlap(other) >= 0.9, difference(other) <= TimingPicker.sameTiming else { return false }
        let all = differences(other)
        return all.count { $0 > TimingPicker.sameTiming } * 5 <= all.count
    }

    /// Words without case, accents and punctuation. Text without spaces counts character by character.
    private static func tokens(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber && !"'’".contains($0) }
            .flatMap { word -> [String] in
                // Looking up the property is slow, and no letter before these has it.
                word.contains { $0.unicodeScalars.first!.value >= 0x2E80 && $0.unicodeScalars.first!.properties.isIdeographic }
                    ? word.map { String($0) }
                    : [String(word.filter { !"'’".contains($0) })]
            }
    }

    /// FNV-1a. Swift's own hash changes with every launch.
    private static func hash(_ lines: [String]) -> String {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in lines.joined(separator: "\n").utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3 }
        let digits = String(hash, radix: 16)
        return String(repeating: "0", count: 16 - digits.count) + digits
    }
}
