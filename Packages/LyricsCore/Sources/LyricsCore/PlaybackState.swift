/// What Spotify is playing, as far as we know, and whether it still answers.
///
/// One failed reading changes nothing here. Spotify has reported "not running" for a second while it was running,
/// so it only counts as closed when macOS says that its process ended.
public struct PlaybackState: Equatable, Sendable {
    public enum Failure: Equatable, Sendable {
        /// No usable answer, for whatever reason. "Not running" belongs here too.
        case noAnswer
        case notAskedYet
        case denied
    }

    public enum Contact: Equatable, Sendable {
        case closed
        /// Spotify is open but has not answered yet.
        case waiting
        case answering
        /// No answer for longer than `patience`.
        case silent
        case notAskedYet
        case denied
    }

    public struct Settings: Equatable, Sendable {
        /// How long the lyrics carry on without an answer.
        public var patience = 5.0
        /// How long readings come more often after a jump. The position Spotify gives right after a resume
        /// can be about 0.3 s off.
        public var settling = 1.0

        public init() {}
    }

    private enum Link: Equatable, Sendable {
        case closed, open, notAskedYet, denied
    }

    public let settings: Settings
    public private(set) var clock = PlaybackClock()
    /// When playback was paused, or nil while it is playing. Minus infinity if it was already paused when we first looked.
    public private(set) var pausedSince: Double?

    private var link = Link.closed
    private var hasAnswered = false
    /// The last answer, or the moment Spotify opened.
    private var heardFrom = -Double.infinity
    /// Readings asked before this moment are out of date.
    private var notBefore = -Double.infinity
    private var lastFailure: Failure?
    /// One reading said "stopped". It takes a second one to believe it.
    private var mayHaveStopped = false
    private var settlesUntil = -Double.infinity
    private var quickReadings = 0

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    public var trackID: String? { clock.trackID }

    public func contact(at time: Double) -> Contact {
        switch link {
        case .closed: .closed
        case .notAskedYet: .notAskedYet
        case .denied: .denied
        case .open where time >= losesPatienceAt: .silent
        case .open: hasAnswered ? .answering : .waiting
        }
    }

    /// When Spotify will count as silent if it does not answer before then.
    public var losesPatienceAt: Double { heardFrom + settings.patience }

    /// How long to wait before asking Spotify again.
    public var nextReading: Double {
        // A few readings in quick succession settle a doubt. If they don't, Spotify is busy and more would not help.
        if clock.needsReading { return quickReadings < 5 ? 0.06 : 0.25 }
        if link == .notAskedYet || link == .denied { return 2 }
        if lastFailure != nil || mayHaveStopped { return 0.5 }
        // While Spotify buffers, the song can go on at any moment.
        return clock.isStalled || notBefore < settlesUntil ? 0.25 : 1
    }

    // MARK: Events

    public mutating func open(at time: Double) {
        guard link == .closed else { return }
        self = PlaybackState(settings: settings)
        link = .open
        heardFrom = time
        notBefore = time
    }

    public mutating func close(at time: Double) {
        self = PlaybackState(settings: settings)
        notBefore = time
    }

    /// The Mac slept or was locked, and nobody asked Spotify anything meanwhile.
    public mutating func wake(at time: Double) {
        clock.forgetPosition()
        heardFrom = time
        notBefore = time
        quickReadings = 0
    }

    public mutating func fail(_ failure: Failure, at time: Double) {
        guard link != .closed, time >= notBefore else { return }
        let isRepeated = lastFailure == failure
        lastFailure = failure
        guard failure != .noAnswer, isRepeated || trackID == nil else { return }
        clock = PlaybackClock()
        pausedSince = nil
        link = failure == .denied ? .denied : .notAskedYet
    }

    public mutating func apply(_ reading: PlaybackReading) {
        guard reading.askedAt >= notBefore else { return }
        notBefore = reading.askedAt
        heardFrom = reading.answeredAt
        link = .open
        hasAnswered = true
        lastFailure = nil

        if reading.state == .stopped {
            if trackID == nil || mayHaveStopped {
                clock = PlaybackClock()
                pausedSince = nil
                mayHaveStopped = false
            } else {
                mayHaveStopped = true
            }
            return
        }
        mayHaveStopped = false

        switch clock.apply(reading) {
        case .started, .trackChanged:
            pausedSince = reading.state == .paused ? -.infinity : nil
            settlesUntil = reading.answeredAt + settings.settling
        case .paused:
            pausedSince = reading.answeredAt
        case .resumed:
            pausedSince = nil
            settlesUntil = reading.answeredAt + settings.settling
        case .seeked:
            settlesUntil = reading.answeredAt + settings.settling
        case .stopped, .steady, .corrected, .suspectedSeek, .stalled, .tooSlow:
            break
        }
        quickReadings = clock.needsReading ? quickReadings + 1 : 0
    }
}
