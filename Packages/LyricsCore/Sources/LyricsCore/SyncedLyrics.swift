/// Lyrics with a time for every line, whichever file format they came from.
public struct SyncedLyrics: Equatable, Sendable {
    public enum Timing: String, Sendable {
        /// Only the start of each line is known.
        case lines
        /// The start of each word is known as well.
        case words
    }

    public var timing: Timing
    /// Sorted by start time. No two lines share a start time, and no line is blank.
    public var lines: [LyricLine]

    public init(timing: Timing, lines: [LyricLine]) {
        self.timing = timing
        self.lines = lines
    }
}

public struct LyricLine: Equatable, Sendable {
    public var startMS: Int
    /// When the singing stops, or nil if the file does not say.
    public var endMS: Int?
    public var text: String
    public var words: [LyricWord]

    public var start: Double { Double(startMS) / 1000 }
    public var end: Double? { endMS.map { Double($0) / 1000 } }

    public init(startMS: Int, endMS: Int? = nil, text: String, words: [LyricWord] = []) {
        self.startMS = startMS
        self.endMS = endMS
        self.text = text
        self.words = words
    }
}

public struct LyricWord: Equatable, Sendable {
    public var startMS: Int
    public var endMS: Int?
    /// As stored in the file, including a trailing space, so that the words join up to the line.
    public var text: String

    public init(startMS: Int, endMS: Int? = nil, text: String) {
        self.startMS = startMS
        self.endMS = endMS
        self.text = text
    }
}

extension SyncedLyrics {
    /// No song comes near these. Anybody can add lyrics to LRCLIB, and working out how to show more could take minutes.
    private static let longestLine = 1000
    private static let mostLines = 2000

    /// Builds the final list from lines in file order. A blank line marks the end of the singing before it. Of lines
    /// that start together, such as a line and its translation, only the first is kept.
    init(timing: Timing, unordered: [LyricLine]) {
        // Swift's sort does not promise to keep equal elements in order, and the order of a line and
        // its translation matters.
        let ordered = unordered.lazy.filter { $0.text.utf16.count <= Self.longestLine }.prefix(Self.mostLines).enumerated()
            .sorted { ($0.element.startMS, $0.offset) < ($1.element.startMS, $1.offset) }
            .map(\.element)

        var result: [LyricLine] = []
        for line in ordered {
            if line.text.isEmpty {
                if let last = result.indices.last, result[last].endMS == nil, line.startMS > result[last].startMS {
                    result[last].endMS = line.startMS
                }
            } else if result.last?.startMS != line.startMS {
                result.append(line)
            }
        }
        self.init(timing: timing, lines: result)
    }
}
