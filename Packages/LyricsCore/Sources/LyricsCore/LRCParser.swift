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

            if let offset = offset(in: rest) {
                offsetMS = offset
                continue
            }

            // A repeated line, such as a chorus, can carry several time stamps.
            var starts: [Int] = []
            while let stamp = timeStamp(atStartOf: rest, between: "[", and: "]") {
                starts.append(stamp.milliseconds)
                rest = stamp.rest.drop(while: \.isWhitespace)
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

    /// Reads `[offset: +250]`, which has to be the whole line.
    private static func offset(in line: Substring) -> Int? {
        guard line.first == "[", line.prefix(8).lowercased() == "[offset:" else { return nil }
        let value = line.dropFirst(8).trimmingCharacters(in: .whitespaces)
        guard value.last == "]" else { return nil }
        let number = value.dropLast().trimmingCharacters(in: .whitespaces)
        return number.drop { "+-".contains($0) }.count <= 7 ? Int(number) : nil
    }

    /// Reads `[1:02]`, `[01:02.34]`, `[01:02:34]` and `[001:02.345]`, or the same between other brackets.
    ///
    /// By hand, because a search opens some twenty records of sixty lines, and regular expressions took half of that time.
    private static func timeStamp(atStartOf text: Substring, between open: Unicode.Scalar, and close: Unicode.Scalar)
        -> (milliseconds: Int, rest: Substring)? {
        let bytes = text.utf8
        var index = bytes.startIndex

        func skip(_ allowed: Unicode.Scalar...) -> Bool {
            guard index < bytes.endIndex, allowed.contains(Unicode.Scalar(bytes[index])) else { return false }
            index = bytes.index(after: index)
            return true
        }
        func number(upTo most: Int) -> (value: Int, digits: Int)? {
            var (value, digits) = (0, 0)
            while digits < most, index < bytes.endIndex, case let byte = bytes[index], (48...57).contains(byte) {
                value = value * 10 + Int(byte - 48)
                digits += 1
                index = bytes.index(after: index)
            }
            return digits > 0 ? (value, digits) : nil
        }

        guard skip(open), let minutes = number(upTo: 3), skip(":"), let seconds = number(upTo: 2) else { return nil }
        var milliseconds = minutes.value * 60_000 + seconds.value * 1000
        if skip(".", ":") {
            guard let fraction = number(upTo: 3) else { return nil }
            milliseconds += fraction.value * [100, 10, 1][fraction.digits - 1]
        }
        return skip(close) ? (milliseconds, text[index...]) : nil
    }

    /// Removes the word times that some files put inside a line, as in `<00:12.34>`.
    private static func cleaned(_ text: Substring) -> String {
        var kept = ""
        var rest = text
        while let bracket = rest.firstIndex(of: "<") {
            kept += rest[..<bracket]
            if let stamp = timeStamp(atStartOf: rest[bracket...], between: "<", and: ">") {
                rest = stamp.rest
            } else {
                kept += "<"
                rest = rest[rest.index(after: bracket)...]
            }
        }
        return (kept + rest).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
