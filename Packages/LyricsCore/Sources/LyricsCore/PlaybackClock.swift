/// One answer from the player. Times are in seconds on a clock that never jumps, such as system uptime.
public struct PlaybackReading: Equatable, Sendable {
    public enum State: String, Sendable {
        case playing, paused, stopped
    }

    public var trackID: String
    public var state: State
    public var position: Double
    public var askedAt: Double
    public var answeredAt: Double

    /// The player looked up its position somewhere between question and answer. The middle is the best guess.
    public var takenAt: Double { (askedAt + answeredAt) / 2 }
    public var duration: Double { answeredAt - askedAt }

    public init(trackID: String, state: State, position: Double, askedAt: Double, answeredAt: Double) {
        self.trackID = trackID
        self.state = state
        self.position = position
        self.askedAt = askedAt
        self.answeredAt = answeredAt
    }
}

/// Predicts the playback position between readings, and tells a seek from ordinary noise.
///
/// It has no clock of its own: every call says what time it is, so any situation can be replayed in a test.
public struct PlaybackClock: Equatable, Sendable {
    public struct Settings: Equatable, Sendable {
        /// Differences smaller than this are noise.
        public var ignoreBelow = 0.040
        /// Differences from here on are a seek, once a second reading agrees.
        public var seekFrom = 0.250
        /// How closely the second reading has to agree.
        public var confirmWithin = 0.100
        /// A slower answer says too little about when the position was looked up.
        public var slowestReading = 0.050
        /// "Playing" but moved less than `stallMovement` in at least `stallTime` means buffering.
        public var stallMovement = 0.050
        public var stallTime = 0.500

        public init() {}
    }

    public enum Outcome: Equatable, Sendable {
        case trackChanged
        case started
        case resumed
        case paused
        case stopped
        /// The prediction was right. The value is how far off it was.
        case steady(Double)
        case corrected(Double)
        /// A large jump. Take another reading straight away to confirm it.
        case suspectedSeek(Double)
        case seeked(Double)
        case stalled
        case tooSlow
    }

    private struct Anchor: Equatable, Sendable {
        var position: Double
        var time: Double
    }

    public let settings: Settings
    public private(set) var trackID: String?
    public private(set) var state: PlaybackReading.State = .stopped
    public private(set) var isStalled = false

    private var anchor: Anchor?
    private var suspect: Anchor?
    /// Where the position was last seen to move, for noticing buffering.
    private var lastMovement: Anchor?

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    /// True while the position is unknown or in doubt, so the next reading should not wait its turn.
    public var needsReading: Bool {
        suspect != nil || (anchor == nil && state != .stopped)
    }

    /// The predicted position in seconds, or nil if it is unknown.
    public func position(at time: Double) -> Double? {
        guard let anchor else { return nil }
        return isMoving ? anchor.position + (time - anchor.time) : anchor.position
    }

    /// When playback will reach `position`, or nil if it is not moving. Can lie in the past.
    public func time(ofPosition position: Double) -> Double? {
        guard let anchor, isMoving else { return nil }
        return anchor.time + (position - anchor.position)
    }

    @discardableResult
    public mutating func apply(_ reading: PlaybackReading) -> Outcome {
        if reading.state == .stopped {
            self = PlaybackClock(settings: settings)
            return .stopped
        }

        let isNewTrack = reading.trackID != trackID
        if isNewTrack {
            let hadTrack = trackID != nil
            self = PlaybackClock(settings: settings)
            trackID = reading.trackID
            state = reading.state
            if reading.state == .paused || !isTooSlow(reading) { reanchor(to: reading) }
            return hadTrack ? .trackChanged : .started
        }

        // While paused the position does not move, so a slow answer is as good as a fast one.
        if reading.state == .paused {
            let wasPlaying = state == .playing
            let jump = anchor.map { reading.position - $0.position } ?? 0
            state = .paused
            reanchor(to: reading)
            if wasPlaying { return .paused }
            return abs(jump) < settings.ignoreBelow ? .steady(jump) : .seeked(jump)
        }

        if isTooSlow(reading) { return .tooSlow }

        guard state == .playing, let predicted = position(at: reading.takenAt) else {
            state = .playing
            reanchor(to: reading)
            return .resumed
        }
        return follow(reading, difference: reading.position - predicted)
    }

    /// Keeps the song but not the place in it. For use after a sleep, when this clock may have stood still.
    public mutating func forgetPosition() {
        anchor = nil
        suspect = nil
        lastMovement = nil
        isStalled = false
    }

    private var isMoving: Bool { state == .playing && !isStalled }

    private func isTooSlow(_ reading: PlaybackReading) -> Bool {
        reading.duration > settings.slowestReading
    }

    private mutating func follow(_ reading: PlaybackReading, difference: Double) -> Outcome {
        if let last = lastMovement, abs(reading.position - last.position) < settings.stallMovement {
            if isStalled { return .stalled }
            if reading.takenAt - last.time >= settings.stallTime {
                isStalled = true
                suspect = nil
                anchor = Anchor(position: reading.position, time: reading.takenAt)
                return .stalled
            }
        } else {
            lastMovement = Anchor(position: reading.position, time: reading.takenAt)
        }

        if isStalled {
            reanchor(to: reading)
            return .resumed
        }

        if abs(difference) < settings.ignoreBelow {
            suspect = nil
            return .steady(difference)
        }
        if abs(difference) < settings.seekFrom {
            reanchor(to: reading)
            return .corrected(difference)
        }

        if let suspect {
            let elapsed = reading.takenAt - suspect.time
            if reading.position - suspect.position < elapsed / 2, abs(reading.position - suspect.position) < settings.stallMovement {
                // It says "playing" but stands still. Taken for a seek, it would be one again a moment later, and so on.
                isStalled = true
                self.suspect = nil
                anchor = Anchor(position: reading.position, time: reading.takenAt)
                return .stalled
            }
            if abs(reading.position - (suspect.position + elapsed)) < settings.confirmWithin {
                reanchor(to: reading)
                return .seeked(difference)
            }
        }
        suspect = Anchor(position: reading.position, time: reading.takenAt)
        return .suspectedSeek(difference)
    }

    private mutating func reanchor(to reading: PlaybackReading) {
        let here = Anchor(position: reading.position, time: reading.takenAt)
        anchor = here
        lastMovement = here
        suspect = nil
        isStalled = false
    }
}
