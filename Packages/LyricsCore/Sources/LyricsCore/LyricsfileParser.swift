/// A document in LRCLIB's own format, which can hold a time for every word.
public struct Lyricsfile: Equatable, Sendable {
    public var title: String?
    public var artist: String?
    public var album: String?
    public var language: String?
    public var durationMS: Int?
    public var isInstrumental: Bool
    public var lyrics: SyncedLyrics
}

public enum LyricsfileError: Error, Equatable {
    case unsupportedVersion
    /// Something the parser does not understand. Never carries the text itself, which may be a lyric.
    case unrecognised(line: Int)
    case invalidField(String)
}

public enum LyricsfileParser {
    public static func parse(_ source: String) throws(LyricsfileError) -> Lyricsfile {
        let root = try Fields(BlockYAML.parse(source), name: "document")
        guard try root.text("version")?.hasPrefix("1.") == true else { throw .unsupportedVersion }

        let metadata = try Fields(root["metadata"] ?? .mapping([:]), name: "metadata")
        let lines = try root.list("lines").map { item throws(LyricsfileError) in
            try line(Fields(item, name: "lines"))
        }
        let hasWords = lines.contains { !$0.words.isEmpty }

        return Lyricsfile(
            title: try metadata.text("title"),
            artist: try metadata.text("artist"),
            album: try metadata.text("album"),
            language: try metadata.text("language"),
            durationMS: try metadata.integer("duration_ms"),
            isInstrumental: try metadata.text("instrumental") == "true",
            lyrics: SyncedLyrics(timing: hasWords ? .words : .lines, unordered: lines)
        )
    }

    private static func line(_ fields: Fields) throws(LyricsfileError) -> LyricLine {
        let words = try fields.list("words").map { item throws(LyricsfileError) in
            let word = try Fields(item, name: "words")
            return LyricWord(
                startMS: try word.required("start_ms"),
                endMS: try word.integer("end_ms"),
                text: try word.text("text") ?? ""
            )
        }
        let end = try fields.integer("end_ms")
        return LyricLine(
            startMS: try fields.required("start_ms"),
            // Without word times, "end_ms" is only the start of the next line. It says nothing about the singing.
            endMS: words.isEmpty ? nil : words.last?.endMS ?? end,
            text: (try fields.text("text") ?? "")
                .split(whereSeparator: \.isWhitespace)
                .joined(separator: " "),
            words: words
        )
    }
}

/// Reads named values from a mapping. Keys that are not asked for are ignored, so additions to the format do no harm.
private struct Fields {
    private let entries: [String: BlockYAML]

    init(_ node: BlockYAML, name: String) throws(LyricsfileError) {
        guard case .mapping(let entries) = node else { throw .invalidField(name) }
        self.entries = entries
    }

    subscript(_ key: String) -> BlockYAML? { entries[key] }

    func text(_ key: String) throws(LyricsfileError) -> String? {
        switch entries[key] {
        case nil: nil
        case .text(let value): value
        default: throw .invalidField(key)
        }
    }

    func integer(_ key: String) throws(LyricsfileError) -> Int? {
        guard let text = try text(key), !text.isEmpty, text != "null", text != "~" else { return nil }
        guard let value = Int(text), value >= 0 else { throw .invalidField(key) }
        return value
    }

    func required(_ key: String) throws(LyricsfileError) -> Int {
        guard let value = try integer(key) else { throw .invalidField(key) }
        return value
    }

    func list(_ key: String) throws(LyricsfileError) -> [BlockYAML] {
        switch entries[key] {
        case nil, .text(""), .text("null"), .text("~"): []
        case .list(let items): items
        default: throw .invalidField(key)
        }
    }
}
