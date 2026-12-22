import Foundation

/// An LRCLIB record can hold two timings of the same lyrics, and they can disagree by several seconds.
/// This picks one of them. They are never mixed.
public enum TimingPicker {
    public struct Choice: Equatable, Sendable {
        public var lyrics: SyncedLyrics
        /// The two timings disagree, so the one that was picked may be wrong.
        public var isUnsure: Bool
    }

    /// Share of words that both texts must have in common before word timing is trusted.
    private static let sameText = 0.8
    private static let sameTiming = 0.35

    /// `lines` comes from the record's LRC text and `document` from its Lyricsfile. Nil if neither has any lines.
    public static func pick(lines: SyncedLyrics?, document: SyncedLyrics?) -> Choice? {
        let lines = lines.flatMap { $0.lines.isEmpty ? nil : $0 }
        let document = document.flatMap { $0.lines.isEmpty ? nil : $0 }
        guard let lines, let document else {
            return (lines ?? document).map { Choice(lyrics: $0, isUnsure: false) }
        }
        let usesWords = document.timing == .words && overlap(lines, document) >= sameText
        return Choice(lyrics: usesWords ? document : lines, isUnsure: difference(lines, document) > sameTiming)
    }

    /// How much of the text is the same, from 0 to 1, whatever the line breaks.
    static func overlap(_ a: SyncedLyrics, _ b: SyncedLyrics) -> Double {
        let (first, second) = (words(of: a), words(of: b))
        let total = first.values.reduce(0, +) + second.values.reduce(0, +)
        guard total > 0 else { return 0 }
        let common = first.reduce(0) { $0 + min($1.value, second[$1.key] ?? 0) }
        return 2 * Double(common) / Double(total)
    }

    /// The typical number of seconds between the same line in both, judged by lines that occur only once.
    static func difference(_ a: SyncedLyrics, _ b: SyncedLyrics) -> Double {
        let (first, second) = (uniqueStarts(in: a), uniqueStarts(in: b))
        let differences = first.compactMap { text, start in second[text].map { abs($0 - start) } }.sorted()
        if !differences.isEmpty { return differences[differences.count / 2] }
        guard let start = a.lines.first?.start, let other = b.lines.first?.start else { return 0 }
        return abs(start - other)
    }

    private static func uniqueStarts(in lyrics: SyncedLyrics) -> [String: Double] {
        Dictionary(grouping: lyrics.lines) { tokens($0.text).joined(separator: " ") }
            .compactMapValues { $0.count == 1 ? $0[0].start : nil }
    }

    private static func words(of lyrics: SyncedLyrics) -> [String: Int] {
        lyrics.lines.flatMap { tokens($0.text) }.reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }

    /// Words without case, accents and punctuation. Text without spaces counts character by character.
    private static func tokens(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber && !"'’".contains($0) }
            .flatMap { word -> [String] in
                word.contains { $0.unicodeScalars.first!.properties.isIdeographic }
                    ? word.map { String($0) }
                    : [String(word.filter { !"'’".contains($0) })]
            }
    }
}
