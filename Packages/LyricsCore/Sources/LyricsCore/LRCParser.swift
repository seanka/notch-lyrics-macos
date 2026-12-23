import Foundation

/// Reads LRC, the common format with a time stamp in front of each line.
///
/// LRC has no strict standard and most files were typed by hand, so anything that is not
/// recognised is skipped instead of rejecting the whole file.
public enum LRCParser {
    public static func parse(_ source: String) -> SyncedLyrics {
        var lines: [LyricLine] = []
        var offsetMS = 0

        for rawLine in source.split(whereSeparator: \.isNewline) {
            var rest = rawLine.drop { $0.isWhitespace || $0 == "\u{FEFF}" }

            // Looking first saves most of the time, because trying a regular expression on every line is slow.
            if rest.prefix(7).lowercased() == "[offset", let match = rest.wholeMatch(of: /\[offset:\s*([+-]?\d{1,7})\s*\]\s*/.ignoresCase()) {
                offsetMS = Int(match.1) ?? 0
                continue
            }

            // A repeated line, such as a chorus, can carry several time stamps.
            var starts: [Int] = []
            while let match = rest.prefixMatch(of: /\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]\s*/) {
                starts.append(milliseconds(minutes: match.1, seconds: match.2, fraction: match.3))
                rest = rest[match.range.upperBound...]
            }
            guard !starts.isEmpty else { continue }

            let text = cleaned(rest)
            lines += starts.map { LyricLine(startMS: $0, text: text) }
        }

        // A positive offset means the lyrics should appear earlier.
        for index in lines.indices {
            lines[index].startMS = max(0, lines[index].startMS - offsetMS)
        }
        return SyncedLyrics(timing: .lines, unordered: lines)
    }

    private static func milliseconds(minutes: Substring, seconds: Substring, fraction: Substring?) -> Int {
        let digits = (fraction.map(String.init) ?? "").padding(toLength: 3, withPad: "0", startingAt: 0)
        return Int(minutes)! * 60_000 + Int(seconds)! * 1000 + Int(digits)!
    }

    /// Removes the word times that some files put inside a line, as in `<00:12.34>`.
    private static func cleaned(_ text: Substring) -> String {
        (text.contains("<") ? text.replacing(/<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>/, with: "") : text)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}
