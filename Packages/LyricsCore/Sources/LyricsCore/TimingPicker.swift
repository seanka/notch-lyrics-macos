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
    static let sameTiming = 0.35

    /// `lines` comes from the record's LRC text and `document` from its Lyricsfile. Nil if neither has any lines.
    public static func pick(lines: SyncedLyrics?, document: SyncedLyrics?) -> Choice? {
        let lines = lines.flatMap { $0.lines.isEmpty ? nil : $0 }
        let document = document.flatMap { $0.lines.isEmpty ? nil : $0 }
        guard let lines, let document else {
            return (lines ?? document).map { Choice(lyrics: $0, isUnsure: false) }
        }
        let (first, second) = (LyricsProfile(lines), LyricsProfile(document))
        let usesWords = document.timing == .words && first.overlap(second) >= sameText
        return Choice(lyrics: usesWords ? document : lines, isUnsure: first.difference(second) > sameTiming)
    }
}
