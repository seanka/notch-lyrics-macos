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

    /// The line that has most recently started at `position` seconds, or nil before the first one.
    public func lineIndex(at position: Double) -> Int? {
        var low = 0
        var high = lines.count
        while low < high {
            let middle = (low + high) / 2
            if lines[middle].start <= position { low = middle + 1 } else { high = middle }
        }
        return low == 0 ? nil : low - 1
    }
}

public struct LyricLine: Equatable, Sendable {
    public var startMS: Int
    /// When the singing stops, or nil if the file does not say.
    public var endMS: Int?
    public var text: String
    /// Other lines with the same start time, such as a translation.
    public var otherTexts: [String]
    public var words: [LyricWord]

    public var start: Double { Double(startMS) / 1000 }
    public var end: Double? { endMS.map { Double($0) / 1000 } }

    public init(startMS: Int, endMS: Int? = nil, text: String, otherTexts: [String] = [], words: [LyricWord] = []) {
        self.startMS = startMS
        self.endMS = endMS
        self.text = text
        self.otherTexts = otherTexts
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
    /// Builds the final list from lines in file order. A blank line marks the end of the singing before it.
    init(timing: Timing, unordered: [LyricLine]) {
        // Swift's sort does not promise to keep equal elements in order, and the order of a line and
        // its translation matters.
        let ordered = unordered.enumerated()
            .sorted { ($0.element.startMS, $0.offset) < ($1.element.startMS, $1.offset) }
            .map(\.element)

        var result: [LyricLine] = []
        for line in ordered {
            if line.text.isEmpty {
                if let last = result.indices.last, result[last].endMS == nil, line.startMS > result[last].startMS {
                    result[last].endMS = line.startMS
                }
            } else if let last = result.indices.last, result[last].startMS == line.startMS {
                if line.text != result[last].text, !result[last].otherTexts.contains(line.text) {
                    result[last].otherTexts.append(line.text)
                }
            } else {
                result.append(line)
            }
        }
        self.init(timing: timing, lines: result)
    }
}
