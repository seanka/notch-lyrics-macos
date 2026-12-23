/// Where a song is in its lyrics, for something that runs on by itself between two readings.
public enum LyricsTime: Equatable, Sendable {
    /// Position zero of the lyrics was at this moment, or would have been.
    case moving(since: Double)
    /// Paused, or waiting for the network.
    case standing(at: Double)

    public func position(at time: Double) -> Double {
        switch self {
        case .moving(let start): time - start
        case .standing(let position): position
        }
    }
}

/// Lights the words of one phrase as they are sung, each as a whole and at its start.
///
/// It is worked out once, for the whole phrase, so that it can be handed over and nobody has to look at the clock
/// again. When the clock itself changes, a new one takes over from it.
public struct Highlight: Equatable, Sendable {
    public struct Moment: Equatable, Sendable {
        public var time: Double
        /// How far the light has come, in words: 2.5 is two words and half of the third.
        public var lit: Double
    }

    /// How long a word takes to light up. Shorter if the next word comes sooner.
    static let fade = 0.18
    /// How long a small correction takes to be caught up with.
    private static let joining = 0.15
    /// A larger difference is a seek. The same limit as for the readings.
    private static let seekFrom = PlaybackClock.Settings().seekFrom

    /// In order. The light moves evenly from one to the next, and stands still before the first and after the last.
    public let moments: [Moment]
    public let time: LyricsTime

    /// `old` is the highlight of the same phrase until now. Without it, the light is exactly where it belongs at once,
    /// even if that takes it away from words that were lit.
    public init(_ words: [SungWord], time: LyricsTime, from now: Double, after old: Highlight? = nil) {
        self.time = time
        let steps = Self.steps(words)
        let planned = Self.value(of: steps, at: time.position(at: now))
        guard let old, abs(time.position(at: now) - old.time.position(at: now)) < Self.seekFrom else {
            moments = [Moment(time: now, lit: planned)] + Self.moments(steps, time, after: now, above: planned)
            return
        }
        // A word that is lit stays lit. If the light was too early, it waits.
        let before = old.lit(at: now)
        let first = Moment(time: now, lit: before)
        guard before < planned else {
            moments = [first] + Self.moments(steps, time, after: now, above: before)
            return
        }
        let joined = now + Self.joining
        let goal = Self.value(of: steps, at: time.position(at: joined))
        moments = [first, Moment(time: joined, lit: goal)] + Self.moments(steps, time, after: joined, above: goal)
    }

    public func lit(at time: Double) -> Double {
        Self.value(of: moments.map { ($0.time, $0.lit) }, at: time)
    }

    /// The light of each word as positions in the song.
    private static func steps(_ words: [SungWord]) -> [(at: Double, lit: Double)] {
        words.enumerated().flatMap { index, word in
            let next = index + 1 < words.count ? words[index + 1].start : .infinity
            return [(word.start, Double(index)), (min(word.start + fade, next), Double(index + 1))]
        }
    }

    /// Everything that is still to come after `now` and brighter than `lit`.
    private static func moments(_ steps: [(at: Double, lit: Double)], _ time: LyricsTime, after now: Double, above lit: Double) -> [Moment] {
        guard case .moving(let start) = time else { return [] }
        var result: [Moment] = []
        for (index, step) in steps.enumerated() where start + step.at > now && step.lit > lit {
            if result.isEmpty, index > 0 {
                // Until here nothing changes, so the light has to know when to start.
                let before = steps[index - 1]
                let part = before.lit < lit ? (lit - before.lit) / (step.lit - before.lit) : 0
                let begins = start + before.at + (step.at - before.at) * part
                if begins > now { result.append(Moment(time: begins, lit: lit)) }
            }
            let next = Moment(time: start + step.at, lit: step.lit)
            if result.last != next { result.append(next) }
        }
        return result
    }

    private static func value(of steps: [(at: Double, lit: Double)], at position: Double) -> Double {
        guard let next = steps.firstIndex(where: { $0.at > position }) else { return steps.last?.lit ?? 0 }
        guard next > 0 else { return steps[0].lit }
        let (from, to) = (steps[next - 1], steps[next])
        return from.lit + (to.lit - from.lit) * (position - from.at) / (to.at - from.at)
    }
}
