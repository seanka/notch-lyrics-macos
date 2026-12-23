import Testing
@testable import LyricsCore

struct ShelfStateTests {
    private let song = "spotify:track:a"

    /// Playing since second 0, with lyrics.
    private func playing() -> ShelfState {
        var shelf = ShelfState()
        shelf.handle(.spotifyOpened, at: 0)
        read(&shelf, 10, at: 0)
        shelf.handle(.lyrics(.found(Session.schedule(for: song)), trackID: song), at: 0)
        return shelf
    }

    private func read(_ shelf: inout ShelfState, _ position: Double, at time: Double) {
        shelf.handle(.reading(PlaybackReading(trackID: song, state: .playing, position: position, askedAt: time, answeredAt: time)), at: time)
    }

    @Test func changesExactlyWhenItSaysItWill() {
        let shelf = playing()
        let display = shelf.display(at: 0)
        #expect(display.cue?.current?.text == "\(song) line 2")
        // Line 3 starts at 11 s and appears 0.15 s early.
        let change = display.changesAt!
        #expect(abs(change - 0.85) < 1e-9)
        #expect(shelf.display(at: change - 0.001).cue?.index == 2)
        #expect(shelf.display(at: change).cue?.index == 3)
        #expect(shelf.display(at: change).changesAt! > change)
    }

    @Test func soundDelayMovesEveryLine() {
        var shelf = playing()
        shelf.handle(.delay(0.2), at: 0)
        #expect(abs(shelf.display(at: 0).changesAt! - 1.05) < 1e-9)
        shelf.handle(.delay(-0.2), at: 0)
        #expect(abs(shelf.display(at: 0).changesAt! - 0.65) < 1e-9)
    }

    @Test func theShiftOfASongAddsToTheSoundDelayAndEndsWithTheSong() {
        var shelf = playing()
        shelf.handle(.delay(0.2), at: 0)
        shelf.handle(.shift(-0.5, trackID: song), at: 0)
        #expect(abs(shelf.display(at: 0).changesAt! - 0.55) < 1e-9)
        shelf.handle(.shift(3, trackID: "spotify:track:late"), at: 0)
        #expect(shelf.shift == -0.5)
        shelf.handle(.reading(PlaybackReading(trackID: "spotify:track:b", state: .playing, position: 0, askedAt: 1, answeredAt: 1)), at: 1)
        #expect(shelf.shift == 0)
        #expect(shelf.delay == 0.2)
    }

    @Test func theTimeInTheLyricsIncludesEverySetting() {
        var shelf = playing()
        #expect(shelf.display(at: 0).time == .moving(since: -10))
        shelf.handle(.delay(0.2), at: 0)
        shelf.handle(.shift(-0.5, trackID: song), at: 0)
        #expect(abs(shelf.display(at: 3).time!.position(at: 3) - 13.3) < 1e-9)
        shelf.handle(.reading(PlaybackReading(trackID: song, state: .paused, position: 13, askedAt: 3, answeredAt: 3)), at: 3)
        #expect(abs(shelf.display(at: 4).time!.position(at: 4) - 13.3) < 1e-9)
        #expect(shelf.display(at: 5.1).time == nil)
        shelf.handle(.hiddenByUser(true), at: 4)
        #expect(shelf.display(at: 4).time == nil)
    }

    // MARK: Earlier and Later

    /// Line 3 starts at 11 s, so it appears 0.85 s after the start here.
    @Test func laterBringsThePreviousLineBackAndEarlierTheNextOne() {
        var shelf = playing()
        #expect(shelf.display(at: 1).cue?.index == 3)
        shelf.handle(.shift(TimingStep.normal, trackID: song), at: 1)
        #expect(shelf.display(at: 1).cue?.index == 2)
        // It is due again exactly as much later.
        #expect(abs(shelf.display(at: 1).changesAt! - 1.1) < 1e-9)
        shelf.handle(.delay(-2 * TimingStep.normal), at: 1)
        #expect(shelf.display(at: 1).cue?.index == 3)
        #expect(shelf.display(at: 1).later == -TimingStep.normal)
    }

    @Test func movingTheLyricsWhilePausedShowsThem() {
        var shelf = playing()
        func readPaused(at time: Double) {
            shelf.handle(.reading(PlaybackReading(trackID: song, state: .paused, position: 11, askedAt: time, answeredAt: time)), at: time)
        }
        readPaused(at: 1)
        #expect(shelf.display(at: 2.9).isOpen)
        #expect(shelf.display(at: 3.1).reason == .paused)
        // Headphones that connect change the delay too, but nobody has asked to see anything.
        readPaused(at: 10)
        shelf.handle(.delay(0.1), at: 10)
        #expect(shelf.display(at: 10).reason == .paused)

        readPaused(at: 20)
        shelf.handle(.movedByUser, at: 20)
        shelf.handle(.delay(TimingStep.normal), at: 20)
        #expect(shelf.display(at: 20).isOpen && shelf.display(at: 20).cue?.index == 2)
        #expect(abs(shelf.display(at: 20).changesAt! - 22) < 1e-9)
        // Every press keeps them there.
        shelf.handle(.movedByUser, at: 21.5)
        readPaused(at: 22)
        #expect(shelf.display(at: 23.4).isOpen)
        #expect(shelf.display(at: 23.6).reason == .paused)
    }

    @Test func movingTheLyricsNeverShowsThemAgainstAnotherReason() {
        var shelf = playing()
        shelf.handle(.microphone(inUse: true), at: 1)
        shelf.handle(.movedByUser, at: 1)
        #expect(shelf.display(at: 1).reason == .microphone)
        shelf.handle(.hiddenByUser(true), at: 1)
        #expect(shelf.display(at: 1).reason == .hiddenByUser)
    }

    @Test func microphoneHidesAtOnceAndForAWhileAfter() {
        var shelf = playing()
        shelf.handle(.microphone(inUse: true), at: 1)
        #expect(shelf.display(at: 1).reason == .microphone)
        shelf.handle(.microphone(inUse: false), at: 3)
        read(&shelf, 13, at: 3)
        #expect(shelf.display(at: 7.9).reason == .microphone)
        read(&shelf, 17, at: 7)
        #expect(shelf.display(at: 7).changesAt == 8)
        #expect(shelf.display(at: 8).isOpen)
    }

    @Test func userAndMicrophoneDoNotCancelEachOther() {
        var shelf = playing()
        shelf.handle(.hiddenByUser(true), at: 1)
        shelf.handle(.microphone(inUse: true), at: 1)
        shelf.handle(.hiddenByUser(false), at: 2)
        #expect(shelf.display(at: 2).reason == .microphone)
    }

    @Test func repeatedMicrophoneNewsDoesNotRestartTheWait() {
        var shelf = playing()
        shelf.handle(.microphone(inUse: false), at: 1)
        #expect(shelf.display(at: 1).isOpen)
    }

    @Test func afterWakingNothingShowsUntilSpotifyAnswers() {
        var shelf = playing()
        shelf.handle(.away(true), at: 1)
        #expect(shelf.display(at: 1).reason == .away)
        shelf.handle(.away(false), at: 2)
        #expect(shelf.display(at: 2).reason == .positionUnknown)
        #expect(shelf.playback.nextReading < 0.1)
        read(&shelf, 100, at: 2.1)
        #expect(shelf.display(at: 2.1).cue == Session.schedule(for: song).cue(at: 100))
    }

    @Test(arguments: [
        (ShelfState.Lyrics.instrumental, ShelfState.Reason.instrumental), (.notSynced, .notSynced),
        (.notFound, .notFound), (.lookupFailed, .lookupFailed), (.lookupsOff, .lookupsOff), (.hiddenForSong, .hiddenForSong),
    ])
    func missingLyricsHaveAReason(lyrics: ShelfState.Lyrics, reason: ShelfState.Reason) {
        var shelf = playing()
        shelf.handle(.lyrics(lyrics, trackID: song), at: 1)
        #expect(shelf.display(at: 1).reason == reason)
    }

    // MARK: The rule that must always hold

    /// Repeatable random numbers, so a failure can be found again by its seed.
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    @Test func noOrderOfEventsShowsALineFromAnotherSong() {
        let songs = (0..<4).map { "spotify:track:\($0)" }
        let schedules = songs.map { Session.schedule(for: $0) }
        var shown = 0

        for seed in 0..<10_000 {
            var dice = Dice(state: UInt64(seed))
            var shelf = ShelfState()
            var time = 0.0
            // A second, much simpler opinion on which song was noticed last.
            var noticed: String?
            var lastAsked = -Double.infinity
            var isAway = false, isHidden = false, microphone = false

            for _ in 0..<40 {
                time += [0, 0.005, 0.06, 0.4, 1, 3, 9].randomElement(using: &dice)!
                switch Int.random(in: 0..<20, using: &dice) {
                case 0..<8:
                    let song = Int.random(in: 0..<4, using: &dice)
                    // Some answers arrive late, after newer ones.
                    let asked = time - [0.01, 0.01, 0.01, 0.2, 2].randomElement(using: &dice)!
                    let state: PlaybackReading.State = Int.random(in: 0..<5, using: &dice) == 0 ? .paused : .playing
                    shelf.handle(.reading(PlaybackReading(trackID: songs[song], state: state, position: .random(in: 0...180, using: &dice),
                                                          askedAt: asked, answeredAt: asked + 0.01)), at: time)
                    if asked >= lastAsked { (noticed, lastAsked) = (songs[song], asked) }
                case 8:
                    let stopped = PlaybackReading(trackID: "", state: .stopped, position: 0, askedAt: time, answeredAt: time)
                    shelf.handle(.reading(stopped), at: time)
                    lastAsked = time
                case 9:
                    shelf.handle(.readingFailed([.noAnswer, .denied, .notAskedYet].randomElement(using: &dice)!), at: time)
                case 10..<15:
                    // Mostly for the current song, but often enough for one that has gone.
                    let current = noticed.flatMap { songs.firstIndex(of: $0) }
                    let song = Bool.random(using: &dice) ? current ?? 0 : Int.random(in: 0..<4, using: &dice)
                    let lyrics: ShelfState.Lyrics = Int.random(in: 0..<6, using: &dice) == 0 ? .notFound : .found(schedules[song])
                    shelf.handle(.lyrics(lyrics, trackID: songs[song]), at: time)
                case 15:
                    microphone = Int.random(in: 0..<4, using: &dice) == 0
                    shelf.handle(.microphone(inUse: microphone), at: time)
                case 16:
                    let wasAway = isAway
                    isAway = Int.random(in: 0..<4, using: &dice) == 0
                    shelf.handle(.away(isAway), at: time)
                    if wasAway, !isAway { lastAsked = time }
                case 17:
                    isHidden = Int.random(in: 0..<4, using: &dice) == 0
                    shelf.handle(.hiddenByUser(isHidden), at: time)
                case 18:
                    shelf.handle(.spotifyClosed, at: time)
                    (noticed, lastAsked) = (nil, time)
                default:
                    shelf.handle(.spotifyOpened, at: time)
                }

                #expect(shelf.playback.nextReading > 0)
                var moment = time
                for _ in 0..<3 {
                    let display = shelf.display(at: moment)
                    let texts = [display.cue?.current?.text, display.cue?.next?.text].compactMap(\.self)
                    shown += texts.count
                    let belongs = texts.allSatisfy { text in noticed.map { text.hasPrefix($0 + " ") } ?? false }
                    guard belongs else { Issue.record("seed \(seed): a line of another song at \(moment)"); return }
                    if isAway || isHidden || microphone, display.cue != nil {
                        Issue.record("seed \(seed): shown while it should be hidden"); return
                    }
                    if (display.cue == nil) != (display.reason != nil) {
                        Issue.record("seed \(seed): nothing shown, and no reason given"); return
                    }
                    guard let next = display.changesAt else { break }
                    guard next > moment else { Issue.record("seed \(seed): stuck at \(moment)"); return }
                    moment = next
                }
            }
        }
        // Proves that the test really had lines to look at.
        #expect(shown > 100_000, "only \(shown) lines")
    }
}
