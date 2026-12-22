/// Works out how much later someone taps on one sound output than on another.
///
/// Taps are stored as positions in the song. A person taps a little early or late on every beat, but
/// about equally so on both outputs, so that habit cancels out and the difference in delay remains.
nonisolated enum TapAnalysis {
    struct Result: Equatable, Sendable {
        /// Positive means the taps came later than on the reference output.
        var delay: Double
        /// One standard error of `delay`.
        var uncertainty: Double
        /// The time between beats. A delay cannot be told apart from one that is a whole beat longer.
        var beat: Double
    }

    /// Each round is a list of tap positions in seconds. All rounds must cover about the same part of one song.
    static func compare(reference: [[Double]], with other: [[Double]]) -> Result? {
        let rounds = reference + other
        let beats = rounds.compactMap(typicalGap)
        guard !reference.isEmpty, !other.isEmpty, beats.count == rounds.count, let origin = reference.first?.first,
              let shortest = beats.min(), let longest = beats.max(), longest < shortest * 1.15 else { return nil }

        // Number the beats, then fit one tempo for everything and a separate starting point per output.
        // A better tempo can change the numbering, so do it again with the fitted value.
        var beat = median(beats)
        var fit: (start: [Double], errors: [Double], counts: [Double])?
        for _ in 0..<3 {
            let numbered = [reference, other].map { group in
                group.flatMap { round in
                    let first = ((round[0] - origin) / beat).rounded()
                    return round.map { (number: first + (($0 - round[0]) / beat).rounded(), position: $0) }
                }
            }
            let centres = numbered.map { group in
                (number: mean(group.map(\.number)), position: mean(group.map(\.position)))
            }
            var above = 0.0, below = 0.0
            for (group, centre) in zip(numbered, centres) {
                for tap in group {
                    above += (tap.number - centre.number) * (tap.position - centre.position)
                    below += (tap.number - centre.number) * (tap.number - centre.number)
                }
            }
            guard below > 0 else { return nil }
            beat = above / below
            let start = centres.map { $0.position - beat * $0.number }
            let errors = zip(numbered, start).map { group, start in
                group.reduce(0) { sum, tap in
                    let error = tap.position - start - beat * tap.number
                    return sum + error * error
                }
            }
            fit = (start, errors, numbered.map { Double($0.count) })
        }

        guard let fit, fit.counts.reduce(0, +) > 3 else { return nil }
        let difference = fit.start[1] - fit.start[0]
        let variance = fit.errors.reduce(0, +) / (fit.counts.reduce(0, +) - 3)
        return Result(
            delay: difference - (difference / beat).rounded() * beat,
            uncertainty: (variance * (1 / fit.counts[0] + 1 / fit.counts[1])).squareRoot(),
            beat: beat
        )
    }

    private static func typicalGap(_ round: [Double]) -> Double? {
        guard round.count >= 4 else { return nil }
        return median(zip(round.dropFirst(), round).map { $0 - $1 })
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }

    private static func mean(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(values.count)
    }
}
