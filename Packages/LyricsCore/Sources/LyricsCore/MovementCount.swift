/// Counts how often the music made the shelf open or close, from the app's event log.
///
/// What the listener did is counted apart: pausing, skipping, hiding the lyrics, a call, locking the Mac.
public struct MovementCount: Equatable, Sendable {
    /// One line of the event log. Only what is needed here.
    public struct Entry: Decodable, Equatable, Sendable {
        public var event: String
        /// On a clock that never jumps.
        public var seconds: Double
        public var open: Bool?
        public var reason: String?
        /// Whether music is playing, in entries called "music".
        public var playing: Bool?
        /// What Spotify announced. The only sign of playback in logs of versions before 0.3.
        public var state: String?
        /// The listener went to this song before the previous one was over. Versions before 0.3 do not say.
        public var skipped: Bool?

        public init(_ event: String, at seconds: Double, open: Bool? = nil, reason: String? = nil, playing: Bool? = nil,
                    state: String? = nil, skipped: Bool? = nil) {
            (self.event, self.seconds, self.open, self.reason) = (event, seconds, open, reason)
            (self.playing, self.state, self.skipped) = (playing, state, skipped)
        }
    }

    /// Closed for one of these reasons, the shelf follows the song.
    private static let musicReasons: Set<String> = [
        "long break", "lookingUp", "instrumental", "notSynced", "notFound", "lookupFailed", "lookupsOff",
    ]
    /// Music can play meanwhile, but it cannot move the shelf.
    private static let hidden: Set<String> = [
        "microphone", "hiddenByUser", "hiddenForSong", "away", "spotifyClosed", "spotifySilent", "waitingForSpotify",
        "permissionNotAsked", "permissionDenied",
    ]

    public private(set) var openings = 0
    public private(set) var closings = 0
    /// Movements with any other cause.
    public private(set) var others = 0
    /// How long music played while the shelf was free to follow it.
    public private(set) var listened = 0.0

    public var byMusic: Int { openings + closings }
    public var perHour: Double? { listened > 0 ? Double(byMusic) / listened * 3600 : nil }

    public init() {}

    /// Adds one log, in the order it was written.
    public mutating func add(_ entries: [Entry]) {
        let saysWhatPlays = entries.contains { $0.event == "music" }
        var isOpen = false, isPlaying = false, wasSkipped = false
        var closedFor = ""
        var before: Double?

        for entry in entries {
            if let before, isPlaying, !Self.hidden.contains(closedFor) { listened += max(entry.seconds - before, 0) }
            before = entry.seconds

            switch entry.event {
            case "music": isPlaying = entry.playing ?? isPlaying
            case "spotify announcement" where !saysWhatPlays: isPlaying = entry.state == "Playing"
            case "away" where !saysWhatPlays, "spotify closed" where !saysWhatPlays: isPlaying = false
            case "song": if entry.skipped == true { wasSkipped = true }
            case "shelf":
                guard let open = entry.open, let reason = entry.reason else { continue }
                if open != isOpen {
                    let follows = Self.isMusic(open ? closedFor : reason)
                    if wasSkipped || !follows { others += 1 } else if open { openings += 1 } else { closings += 1 }
                    // The skip explains the closing and the opening after it, and nothing later.
                    if open { wasSkipped = false }
                    isOpen = open
                }
                closedFor = open ? "" : reason
                if !saysWhatPlays { isPlaying = open || (isPlaying && reason != "paused") }
            default: break
            }
        }
    }

    private static func isMusic(_ reason: String) -> Bool {
        // An advert or a podcast comes with its kind in brackets.
        musicReasons.contains(reason) || reason.hasPrefix("notASong")
    }
}
