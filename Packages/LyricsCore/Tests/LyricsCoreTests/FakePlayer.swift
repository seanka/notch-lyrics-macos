@testable import LyricsCore

/// Stands in for Spotify. The test says what the listener does, and the player knows where it is at any moment.
struct FakePlayer {
    struct Moment {
        var time: Double
        var track: String?
        var state = PlaybackReading.State.playing
        var position = 0.0
        /// False while buffering: it says "playing" but stands still.
        var moves = true
        var isOpen = true
        /// Spotify announces track changes, pauses and resumes, but never seeks.
        var isAnnounced = true
    }

    private(set) var moments: [Moment] = []

    func now(_ time: Double) -> Moment {
        var moment = moments.last { $0.time <= time } ?? Moment(time: time, state: .stopped, isOpen: false)
        if moment.state == .playing, moment.moves { moment.position += time - moment.time }
        moment.time = time
        return moment
    }

    private mutating func change(at time: Double, _ edit: (inout Moment) -> Void) {
        var moment = now(time)
        moment.isAnnounced = true
        moment.isOpen = true
        edit(&moment)
        moments.append(moment)
    }

    mutating func play(_ track: String, from position: Double = 0, at time: Double, isAnnounced: Bool = true) {
        change(at: time) {
            ($0.track, $0.position, $0.state, $0.moves, $0.isAnnounced) = (track, position, .playing, true, isAnnounced)
        }
    }

    mutating func pause(at time: Double) {
        change(at: time) { $0.state = .paused }
    }

    mutating func resume(at time: Double, skipping: Double = 0) {
        change(at: time) { ($0.state, $0.position) = (.playing, $0.position + skipping) }
    }

    mutating func seek(to position: Double, at time: Double) {
        change(at: time) { ($0.position, $0.isAnnounced) = (position, false) }
    }

    mutating func buffer(at time: Double, for seconds: Double) {
        change(at: time) { ($0.moves, $0.isAnnounced) = (false, false) }
        change(at: time + seconds) { ($0.moves, $0.isAnnounced) = (true, false) }
    }

    mutating func quit(at time: Double) {
        change(at: time) { ($0.track, $0.state, $0.isOpen) = (nil, .stopped, false) }
    }
}

/// Runs the shelf next to a fake player, asking for readings the way the app does, and notes what it shows.
struct Session {
    struct Sample {
        var time: Double
        var display: ShelfState.Display
        var truth: FakePlayer.Moment
    }

    var player = FakePlayer()
    var shelf = ShelfState()
    /// How long Spotify takes to answer, as a function of time.
    var answersIn: (Double) -> Double = { _ in 0.02 }
    /// Readings asked at these times fail.
    var failsWith: (Double) -> PlaybackState.Failure? = { _ in nil }
    var lookupTakes: (String) -> Double = { _ in 0.4 }
    var makeSchedule: (String) -> LineSchedule = { Session.schedule(for: $0) }
    /// Things the user does, at their times.
    var actions: [(time: Double, event: ShelfState.Event)] = []
    /// No readings are made meanwhile, as when the Mac sleeps.
    var away: ClosedRange<Double>?
    private(set) var samples: [Sample] = []
    private(set) var readings = 0
    private(set) var failures = 0

    static let step = 0.005

    /// One line every three seconds from second 2 on. Each names its song, so a mix-up is easy to spot.
    static func lyrics(for track: String) -> SyncedLyrics {
        SyncedLyrics(timing: .lines, lines: (0..<60).map {
            LyricLine(startMS: 2000 + $0 * 3000, text: "\(track) line \($0)")
        })
    }

    static func schedule(for track: String) -> LineSchedule {
        LineSchedule(lyrics(for: track), splitter: PhraseSplitter(maxWidth: 1000) { Double($0.count) * 8 })
    }

    mutating func run(until end: Double) {
        var time = 0.0
        var nextReading = 0.0
        var lookup: (track: String, arrives: Double)?
        var answers: [(track: String, arrives: Double)] = []
        var isOpen = false
        var isAway = false
        var announced = 0
        var schedules: [String: LineSchedule] = [:]

        while time < end {
            let truth = player.now(time)
            if truth.isOpen != isOpen {
                isOpen = truth.isOpen
                shelf.handle(isOpen ? .spotifyOpened : .spotifyClosed, at: time)
                nextReading = time
            }
            if (away?.contains(time) ?? false) != isAway {
                isAway.toggle()
                shelf.handle(.away(isAway), at: time)
                nextReading = time
            }
            while announced < player.moments.count, player.moments[announced].time <= time {
                if player.moments[announced].isAnnounced { nextReading = time }
                announced += 1
            }

            if isOpen, !isAway, time >= nextReading {
                readings += 1
                let answered = time + answersIn(time)
                if let failure = failsWith(time) {
                    failures += 1
                    shelf.handle(.readingFailed(failure), at: answered)
                } else {
                    let middle = player.now((time + answered) / 2)
                    shelf.handle(.reading(PlaybackReading(trackID: middle.track ?? "", state: middle.state, position: middle.position,
                                                          askedAt: time, answeredAt: answered)), at: answered)
                }
                time = answered
                nextReading = answered + shelf.playback.nextReading
            }

            if let track = shelf.trackID, lookup?.track != track {
                lookup = (track, time + lookupTakes(track))
                answers.append(lookup!)
            }
            if shelf.trackID == nil { lookup = nil }
            for action in actions where action.time <= time { shelf.handle(action.event, at: time) }
            actions.removeAll { $0.time <= time }
            for answer in answers where answer.arrives <= time {
                let schedule = schedules[answer.track] ?? makeSchedule(answer.track)
                schedules[answer.track] = schedule
                shelf.handle(.lyrics(.found(schedule), trackID: answer.track), at: time)
            }
            answers.removeAll { $0.arrives <= time }

            samples.append(Sample(time: time, display: shelf.display(at: time), truth: player.now(time)))
            time += Self.step
        }
    }

    func samples(_ range: ClosedRange<Double>) -> [Sample] {
        samples.filter { range.contains($0.time) }
    }

    /// Seconds within `range` in which the shelf shows another line than the one being sung.
    func secondsWrong(_ range: ClosedRange<Double>) -> Double {
        var schedules: [String: LineSchedule] = [:]
        let wrong = samples(range).count { sample in
            guard let track = sample.truth.track, sample.truth.isOpen else { return sample.display.isOpen }
            let schedule = schedules[track] ?? Self.schedule(for: track)
            schedules[track] = schedule
            return sample.display.cue != schedule.cue(at: sample.truth.position)
        }
        return Double(wrong) * Self.step
    }

    /// Lines of any song but the one that is really playing.
    func secondsOfOldSong(_ range: ClosedRange<Double>) -> Double {
        Double(samples(range).count { sample in
            guard let text = sample.display.cue?.current?.text ?? sample.display.cue?.next?.text else { return false }
            return !text.hasPrefix("\(sample.truth.track ?? "none") ")
        }) * Self.step
    }
}
