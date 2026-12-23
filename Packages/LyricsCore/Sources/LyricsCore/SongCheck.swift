/// Makes sure that a position belongs to the song it is reported for.
///
/// The player does not give both in one answer. If it names the same song before and after the position was read, the
/// position is from that song. "Before" can be the end of the previous reading, which saves one question a second.
public struct SongCheck: Sendable {
    /// Seconds. After a longer pause the song is asked for again.
    public static let remembersFor = 2.0

    public enum Outcome<Answer> {
        case nothingLoaded
        /// The song changed each time, so nothing fits together.
        case changed
        case fits(trackID: String, answer: Answer, askedAt: Double, answeredAt: Double)
    }

    private var last: (trackID: String, time: Double)?

    public init() {}

    public mutating func read<Answer, Failure>(
        song: () throws(Failure) -> String?, position: () throws(Failure) -> Answer, now: () -> Double
    ) throws(Failure) -> Outcome<Answer> {
        var before = last.flatMap { now() - $0.time <= Self.remembersFor ? $0.trackID : nil }
        // Stays empty if anything below fails.
        last = nil
        if before == nil { before = try song() }

        // A new song usually shows up here first. Then one more round is enough.
        for _ in 1...2 {
            guard let known = before else { return .nothingLoaded }
            let askedAt = now()
            let answer = try position()
            let answeredAt = now()
            before = try song()
            if before == known {
                last = (known, now())
                return .fits(trackID: known, answer: answer, askedAt: askedAt, answeredAt: answeredAt)
            }
        }
        return before == nil ? .nothingLoaded : .changed
    }
}
