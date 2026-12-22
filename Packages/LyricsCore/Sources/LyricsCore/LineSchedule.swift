/// A song's lyrics as a list of moments at which the shelf changes.
public struct LineSchedule: Equatable, Sendable {
    /// What the shelf looks like from `position` on, until the next cue.
    public struct Cue: Equatable, Sendable {
        public var position: Double
        /// Counts phrases from the start of the song. -1 before the first one.
        public var index: Int
        public var current: Phrase?
        /// The phrase after it, which belongs in the second row.
        public var next: Phrase?
        public var isOpen: Bool
    }

    public struct Settings: Equatable, Sendable {
        /// Lines appear early by this much, because reading takes a moment.
        public var lead = 0.15
        /// How long before a line the shelf opens.
        public var opensBefore = 0.6
        /// The shelf closes in a break at least this long, counted from the end of the singing.
        public var longBreak = 8.0
        /// How long a line stays after its last word when a long break follows.
        public var lingers = 0.5
        /// If nobody knows when the singing ends: how long a line stays, and how far away the next one has to be.
        public var staysWithoutEnd = 8.0
        public var longGapWithoutEnd = 12.0

        public init() {}
    }

    public let cues: [Cue]
    /// The width of the widest line, even if it is split. The shelf keeps one width for the whole song.
    public let widestLine: Double

    public init(_ lyrics: SyncedLyrics, splitter: PhraseSplitter, settings: Settings = Settings()) {
        widestLine = lyrics.lines.map { splitter.measure($0.text) }.max() ?? 0

        var phrases: [Phrase] = []
        /// When the shelf closes, by the index of the last phrase before the break.
        var closing: [Int: Double] = [:]
        for (number, line) in lyrics.lines.enumerated() {
            let next = number + 1 < lyrics.lines.count ? lyrics.lines[number + 1].start : .infinity
            var closes: Double?
            if let end = line.end, end >= line.start {
                if next - end >= settings.longBreak { closes = end + settings.lingers }
            } else if next - line.start >= settings.longGapWithoutEnd {
                closes = line.start + settings.staysWithoutEnd
            }
            phrases += splitter.split(line, until: closes ?? next)
            if let closes { closing[phrases.count - 1] = closes }
        }

        var cues = [Cue(position: -.infinity, index: -1, current: nil, next: phrases.first, isOpen: false)]
        if let first = phrases.first {
            cues.append(Cue(position: first.start - settings.opensBefore, index: -1, current: nil, next: first, isOpen: true))
        }
        for (index, phrase) in phrases.enumerated() {
            let next = index + 1 < phrases.count ? phrases[index + 1] : nil
            cues.append(Cue(position: phrase.start - settings.lead, index: index, current: phrase, next: next, isOpen: true))
            guard let closes = closing[index] else { continue }
            cues.append(Cue(position: closes, index: index, current: phrase, next: next, isOpen: false))
            if let next {
                cues.append(Cue(position: next.start - settings.opensBefore, index: index, current: nil, next: next, isOpen: true))
            }
        }
        self.cues = cues
    }

    public func cue(at position: Double) -> Cue {
        cues[place(at: position)]
    }

    public func nextCue(after position: Double) -> Cue? {
        let next = place(at: position) + 1
        return next < cues.count ? cues[next] : nil
    }

    private func place(at position: Double) -> Int {
        var low = 0
        var high = cues.count
        while high - low > 1 {
            let middle = (low + high) / 2
            if cues[middle].position <= position { low = middle } else { high = middle }
        }
        return low
    }
}
