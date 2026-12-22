import Foundation
import Testing
@testable import LyricsCore

/// The playback cases listed in section 8 of PLAN.md.
struct PlaybackCaseTests {
    private let a = "spotify:track:a"
    private let b = "spotify:track:b"

    private func playing(from position: Double = 0) -> Session {
        var session = Session()
        session.player.play(a, from: position, at: 0.1)
        return session
    }

    @Test func followsASongFromTheStart() {
        var session = playing()
        session.run(until: 60)
        #expect(session.secondsWrong(1...60) < 0.05)
        #expect(session.readings < 70)
    }

    @Test func naturalTrackChange() {
        var session = playing(from: 150)
        session.player.play(b, at: 30)
        session.run(until: 60)
        #expect(session.secondsOfOldSong(0...60) < 0.05)
        #expect(session.secondsWrong(1...29.9) < 0.05)
        #expect(session.secondsWrong(31...60) < 0.05)
    }

    @Test func unannouncedTrackChangeIsNoticedWithinASecond() {
        var session = playing(from: 150)
        session.player.play(b, at: 30.3, isAnnounced: false)
        session.run(until: 40)
        #expect(session.secondsOfOldSong(0...40) < 1.1)
        #expect(session.secondsOfOldSong(31.4...40) == 0)
    }

    @Test func tenQuickSkips() {
        var session = playing(from: 20)
        for skip in 1...10 { session.player.play("spotify:track:\(skip)", at: 10 + Double(skip) * 0.3) }
        session.lookupTakes = { _ in 0.7 }
        session.run(until: 40)
        #expect(session.secondsOfOldSong(0...40) < 0.3)
        #expect(session.secondsWrong(14.5...40) < 0.05)
    }

    @Test(arguments: [100.0, 12.0]) func seek(to target: Double) {
        var session = playing(from: 40)
        session.player.seek(to: target, at: 20.4)
        session.run(until: 40)
        #expect(session.secondsWrong(1...20.3) < 0.05)
        #expect(session.secondsWrong(20.4...40) < 1.2)
        #expect(session.secondsWrong(21.6...40) < 0.05)
    }

    @Test(arguments: [2.0, 7200.0]) func pause(lasting length: Double) {
        var session = playing(from: 10)
        session.player.pause(at: 10)
        session.player.resume(at: 10 + length, skipping: 0.3)
        // Two hours in steps of 5 ms would take a while, so skip the middle.
        if length > 100 {
            session.run(until: 20)
            #expect(session.samples(10.1...11.9).allSatisfy { $0.display.isOpen })
            #expect(session.samples(12.1...20).allSatisfy { $0.display.reason == .paused })
            var shelf = session.shelf
            let resumed = PlaybackReading(trackID: a, state: .playing, position: 20.2, askedAt: 7210, answeredAt: 7210.02)
            shelf.handle(.reading(resumed), at: 7210.02)
            #expect(shelf.display(at: 7211).cue == Session.schedule(for: a).cue(at: 21.19))
        } else {
            session.run(until: 30)
            #expect(session.secondsWrong(1...30) < 0.15)
        }
    }

    @Test func resumeCorrectsTheFirstReading() {
        var shelf = ShelfState()
        shelf.handle(.spotifyOpened, at: 0)
        func read(_ position: Double, _ state: PlaybackReading.State, at time: Double) {
            shelf.handle(.reading(PlaybackReading(trackID: a, state: state, position: position, askedAt: time, answeredAt: time)), at: time)
        }
        read(10, .playing, at: 1)
        read(12, .paused, at: 3)
        #expect(shelf.playback.nextReading == 1)
        // Right after the resume, Spotify still gives the position of the pause.
        read(12, .playing, at: 10)
        #expect(shelf.playback.nextReading == 0.25)
        read(12.55, .playing, at: 10.25)
        #expect(shelf.playback.nextReading == 0.06)
        read(12.61, .playing, at: 10.31)
        #expect(abs(shelf.playback.clock.position(at: 11)! - 13.3) < 0.001)
    }

    @Test(arguments: [PlaybackState.Failure.noAnswer, .denied, .notAskedYet])
    func oneFailedReadingChangesNothing(failure: PlaybackState.Failure) {
        var session = playing(from: 10)
        // Readings after a failure come half a second apart, so exactly one falls into this window.
        session.failsWith = { (10...10.999).contains($0) && $0.truncatingRemainder(dividingBy: 1) < 0.5 ? failure : nil }
        session.run(until: 30)
        #expect(session.failures == 1)
        #expect(session.secondsWrong(1...30) < 0.05)
        #expect(session.samples(1...30).allSatisfy { $0.display.isOpen })
    }

    @Test func spotifyLookingClosedForASecondChangesNothing() {
        var session = playing(from: 10)
        session.failsWith = { (10...11.4).contains($0) ? .noAnswer : nil }
        session.run(until: 30)
        #expect(session.secondsWrong(1...30) < 0.05)
    }

    @Test func oneStoppedReadingChangesNothing() {
        var shelf = ShelfState()
        shelf.handle(.spotifyOpened, at: 0)
        shelf.handle(.reading(PlaybackReading(trackID: a, state: .playing, position: 10, askedAt: 1, answeredAt: 1)), at: 1)
        shelf.handle(.lyrics(.found(Session.schedule(for: a)), trackID: a), at: 1)
        let stopped = { PlaybackReading(trackID: "", state: .stopped, position: 0, askedAt: $0, answeredAt: $0) }
        shelf.handle(.reading(stopped(2)), at: 2)
        #expect(shelf.display(at: 2).isOpen)
        shelf.handle(.reading(stopped(2.5)), at: 2.5)
        #expect(shelf.display(at: 2.5).reason == .nothingPlaying)
    }

    @Test func noAnswerForLongHidesTheLineAndRecovers() {
        var session = playing(from: 10)
        session.failsWith = { (10...20).contains($0) ? .noAnswer : nil }
        session.run(until: 30)
        #expect(session.samples(10...14).allSatisfy { $0.display.isOpen })
        #expect(session.samples(15.1...20).allSatisfy { $0.display.reason == .spotifySilent })
        #expect(session.secondsWrong(20.6...30) < 0.05)
    }

    @Test func repeatOne() {
        var session = playing(from: 150)
        session.player.seek(to: 0, at: 30)
        session.run(until: 60)
        #expect(session.secondsWrong(31.2...60) < 0.05)
    }

    @Test func buffering() {
        var session = playing(from: 10)
        session.player.buffer(at: 11, for: 6)
        session.run(until: 40)
        // The line stays and does not run ahead.
        #expect(session.samples(1...40).allSatisfy { $0.display.isOpen })
        #expect(session.secondsWrong(13...17) < 0.05)
        #expect(session.secondsWrong(18.3...40) < 0.05)
    }

    @Test func sleepInTheMiddleOfALine() {
        var session = playing(from: 10)
        // The song goes on for a while after the Mac wakes, somewhere else than the clock would expect.
        session.player.seek(to: 80, at: 15)
        session.away = 12...20
        session.run(until: 40)
        #expect(session.samples(12.1...19.9).allSatisfy { !$0.display.isOpen && $0.display.reason == .away })
        #expect(session.secondsWrong(20.1...40) < 0.05)
    }

    @Test func spotifyQuitsInTheMiddleOfALine() {
        var session = playing(from: 10)
        session.player.quit(at: 12)
        session.player.play(b, from: 30, at: 20)
        session.run(until: 40)
        #expect(session.samples(12.05...19.95).allSatisfy { $0.display.reason == .spotifyClosed })
        #expect(session.secondsWrong(21...40) < 0.05)
    }

    @Test func readingFromBeforeTheQuitDoesNotReopenAnything() {
        var shelf = ShelfState()
        shelf.handle(.spotifyOpened, at: 0)
        shelf.handle(.spotifyClosed, at: 5)
        let late = PlaybackReading(trackID: a, state: .playing, position: 10, askedAt: 4.98, answeredAt: 5.01)
        shelf.handle(.reading(late), at: 5.01)
        #expect(shelf.trackID == nil)
        #expect(shelf.display(at: 5.01).reason == .spotifyClosed)
    }

    @Test func permissionRemoved() {
        var session = playing(from: 10)
        session.failsWith = { (12...20).contains($0) ? .denied : nil }
        session.run(until: 40)
        #expect(session.samples(13.7...20).allSatisfy { $0.display.reason == .permissionDenied })
        #expect(session.secondsWrong(21.5...40) < 0.05)
    }

    @Test func slowReplies() {
        var session = playing(from: 10)
        // Every reading but one in five is too slow to use.
        session.answersIn = { Int($0) % 5 == 0 ? 0.02 : 0.3 }
        session.run(until: 40)
        #expect(session.secondsWrong(6...40) < 0.05)
    }

    @Test func onlySlowRepliesDoNotFloodSpotify() {
        var session = playing(from: 10)
        session.answersIn = { _ in 0.08 }
        session.run(until: 60)
        #expect(session.readings < 200)
        #expect(session.samples.allSatisfy { !$0.display.isOpen })
    }

    @Test func lookupThatFinishesAfterTheSongHasChanged() {
        var session = playing(from: 10)
        session.player.play(b, from: 50, at: 5)
        session.lookupTakes = { $0 == "spotify:track:a" ? 10 : 0.5 }
        session.run(until: 30)
        #expect(session.secondsOfOldSong(0...30) == 0)
        #expect(session.secondsWrong(6...30) < 0.05)
    }

    @Test func pausedSongIsNotShownWhenTheAppStarts() {
        var session = playing(from: 10)
        session.player.pause(at: 0.1)
        session.run(until: 10)
        #expect(session.samples.allSatisfy { !$0.display.isOpen })
    }

    @Test func advertsAndPodcastsHaveAReason() {
        for (id, kind) in [("spotify:ad:x", Track.Kind.advert), ("spotify:episode:x", .podcast), ("spotify:local:x", .localFile)] {
            var session = Session()
            session.player.play(id, at: 0.1)
            session.run(until: 2)
            #expect(session.samples.last?.display.reason == .notASong(kind))
        }
    }
}
