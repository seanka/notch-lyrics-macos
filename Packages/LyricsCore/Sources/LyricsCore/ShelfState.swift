/// Decides what the shelf shows.
///
/// It takes events and the time they happened, and has no clock, window or network of its own. So anything seen
/// in daily use can be replayed as a test.
public struct ShelfState: Equatable, Sendable {
    public enum Lyrics: Equatable, Sendable {
        case found(LineSchedule)
        case instrumental
        /// There are lyrics, but without times.
        case notSynced
        case notFound
        case lookupFailed
        /// Not known yet, and the user turned looking up off.
        case lookupsOff
        /// The user does not want lyrics for this song.
        case hiddenForSong
    }

    public enum Event: Equatable, Sendable {
        case spotifyOpened
        case spotifyClosed
        case reading(PlaybackReading)
        case readingFailed(PlaybackState.Failure)
        /// The answer of a lookup. It can arrive after the song has changed.
        case lyrics(Lyrics, trackID: String)
        case microphone(inUse: Bool)
        /// Asleep or locked.
        case away(Bool)
        case hiddenByUser(Bool)
        /// Seconds by which lyrics should appear later on the current sound output. Negative means earlier.
        case delay(Double)
        /// The same for one song, on top of the sound output. It can arrive after the song has changed.
        case shift(Double, trackID: String)
        /// The user has just moved the lyrics by one of these two, and wants to see it.
        case movedByUser
    }

    /// Why nothing is shown.
    public enum Reason: Equatable, Sendable {
        case spotifyClosed, waitingForSpotify, spotifySilent, permissionNotAsked, permissionDenied
        case away, hiddenByUser, microphone
        case nothingPlaying, notASong(Track.Kind), paused, positionUnknown
        case lookingUp, instrumental, notSynced, notFound, lookupFailed, lookupsOff, hiddenForSong
    }

    public struct Display: Equatable, Sendable {
        public var trackID: String?
        /// Nil whenever there is a reason to show nothing.
        public var cue: LineSchedule.Cue?
        /// Where the song is in the lyrics, with every setting included. Nil whenever the cue is.
        public var time: LyricsTime?
        /// Seconds by which the settings make the lyrics later than the song. `time` includes them.
        public var later = 0.0
        public var reason: Reason?
        /// When this will change without any new event.
        public var changesAt: Double?

        /// Closed without a reason means a long break in the singing.
        public var isOpen: Bool { cue?.isOpen ?? false }
    }

    public struct Settings: Equatable, Sendable {
        /// Also after the user has moved the lyrics while the song is paused.
        public var staysAfterPause = 2.0
        public var staysHiddenAfterMicrophone = 5.0

        public init() {}
    }

    /// Smaller than any real difference in time, and larger than any rounding error.
    private static let tiny = 1e-6

    public let settings: Settings
    public private(set) var playback = PlaybackState()
    /// Always for the current song. Nil while it is being looked up.
    public private(set) var lyrics: Lyrics?
    public private(set) var isHiddenByUser = false
    public private(set) var delay = 0.0
    /// Always for the current song.
    public private(set) var shift = 0.0

    private var isAway = false
    private var microphoneInUse = false
    private var microphoneFreeSince = -Double.infinity
    private var movedByUserAt = -Double.infinity

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    public var trackID: String? { playback.trackID }

    public mutating func handle(_ event: Event, at time: Double) {
        let songBefore = trackID
        switch event {
        case .spotifyOpened: playback.open(at: time)
        case .spotifyClosed: playback.close(at: time)
        case .reading(let reading): playback.apply(reading)
        case .readingFailed(let failure): playback.fail(failure, at: time)
        case .lyrics(let found, let id): if id == trackID { lyrics = found }
        case .microphone(let inUse):
            if microphoneInUse, !inUse { microphoneFreeSince = time }
            microphoneInUse = inUse
        case .away(let away):
            if isAway, !away { playback.wake(at: time) }
            isAway = away
        case .hiddenByUser(let hidden): isHiddenByUser = hidden
        case .delay(let seconds): delay = seconds
        case .shift(let seconds, let id): if id == trackID { shift = seconds }
        case .movedByUser: movedByUserAt = time
        }
        // Nothing of the old song may outlive it.
        if trackID != songBefore { (lyrics, shift) = (nil, 0) }
    }

    public func display(at time: Double) -> Display {
        let now = time + Self.tiny
        var changes: [Double] = []
        var display = Display(trackID: trackID, later: delay + shift)

        display.reason = reason(at: now, changes: &changes)
        if display.reason == nil, case .found(let schedule) = lyrics, let position = playback.clock.position(at: now) {
            let later = display.later
            display.cue = schedule.cue(at: position - later)
            display.time = playback.clock.time(ofPosition: later).map { .moving(since: $0) } ?? .standing(at: position - later)
            if let next = schedule.nextCue(after: position - later),
               let change = playback.clock.time(ofPosition: next.position + later) {
                changes.append(change)
            }
        }
        display.changesAt = changes.filter { $0 > now }.min()
        return display
    }

    /// The most important reason to show nothing, or nil if there is none.
    private func reason(at now: Double, changes: inout [Double]) -> Reason? {
        switch playback.contact(at: now) {
        case .closed: return .spotifyClosed
        case .notAskedYet: return .permissionNotAsked
        case .denied: return .permissionDenied
        case .silent: return isAway ? .away : .spotifySilent
        case .waiting, .answering: changes.append(playback.losesPatienceAt)
        }
        if isAway { return .away }
        if isHiddenByUser { return .hiddenByUser }
        if microphoneInUse { return .microphone }
        let microphoneOver = microphoneFreeSince + settings.staysHiddenAfterMicrophone
        if now < microphoneOver {
            changes.append(microphoneOver)
            return .microphone
        }
        guard let trackID else {
            return playback.contact(at: now) == .waiting ? .waitingForSpotify : .nothingPlaying
        }
        let kind = Track.Kind(trackID: trackID)
        guard kind == .song else { return .notASong(kind) }
        switch lyrics {
        case nil: return .lookingUp
        case .instrumental: return .instrumental
        case .notSynced: return .notSynced
        case .notFound: return .notFound
        case .lookupFailed: return .lookupFailed
        case .lookupsOff: return .lookupsOff
        case .hiddenForSong: return .hiddenForSong
        case .found: break
        }
        if let pausedSince = playback.pausedSince {
            let closes = max(pausedSince, movedByUserAt) + settings.staysAfterPause
            guard now < closes else { return .paused }
            changes.append(closes)
        }
        return playback.clock.position(at: now) == nil ? .positionUnknown : nil
    }
}
