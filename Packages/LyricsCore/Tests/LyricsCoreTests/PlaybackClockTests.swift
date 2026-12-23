import Testing
@testable import LyricsCore

struct PlaybackClockTests {
    private func reading(_ position: Double, at time: Double, _ state: PlaybackReading.State = .playing,
                         track: String = "a", took: Double = 0.004) -> PlaybackReading {
        PlaybackReading(trackID: track, state: state, position: position, askedAt: time - took / 2, answeredAt: time + took / 2)
    }

    private func playing(from position: Double = 10, at time: Double = 100) -> PlaybackClock {
        var clock = PlaybackClock()
        #expect(clock.apply(reading(position, at: time)) == .started)
        return clock
    }

    private func expect(_ value: Double?, near expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
        guard let value else { Issue.record("no value", sourceLocation: sourceLocation); return }
        #expect(abs(value - expected) < 1e-6, sourceLocation: sourceLocation)
    }

    @Test func predictsBetweenReadings() {
        let clock = playing()
        expect(clock.position(at: 100), near: 10)
        expect(clock.position(at: 103.5), near: 13.5)
        expect(clock.time(ofPosition: 17.8), near: 107.8)
        #expect(!clock.needsReading)
    }

    @Test func ignoresNoiseAndCorrectsSmallErrors() {
        var clock = playing()
        guard case .steady(let noise) = clock.apply(reading(11.03, at: 101)) else { Issue.record("expected steady"); return }
        #expect(abs(noise - 0.03) < 1e-6)
        expect(clock.position(at: 101), near: 11)
        guard case .corrected = clock.apply(reading(12.059, at: 102)) else { Issue.record("expected corrected"); return }
        expect(clock.position(at: 102), near: 12.059)
    }

    @Test(arguments: [60.0, 2.0]) func seekNeedsASecondReading(target: Double) {
        var clock = playing()
        guard case .suspectedSeek = clock.apply(reading(target, at: 101)) else { Issue.record("expected suspicion"); return }
        #expect(clock.needsReading)
        expect(clock.position(at: 101), near: 11)
        guard case .seeked = clock.apply(reading(target + 0.06, at: 101.06)) else { Issue.record("expected seek"); return }
        #expect(!clock.needsReading)
        expect(clock.position(at: 102.06), near: target + 1.06)
    }

    @Test func oneStrangeReadingChangesNothing() {
        var clock = playing()
        clock.apply(reading(90, at: 101))
        guard case .steady = clock.apply(reading(11.06, at: 101.06)) else { Issue.record("expected steady"); return }
        #expect(!clock.needsReading)
        expect(clock.position(at: 102), near: 12)
    }

    @Test func seekWhileStillDraggingFollowsTheLastPlace() {
        var clock = playing()
        clock.apply(reading(60, at: 101))
        guard case .suspectedSeek = clock.apply(reading(80, at: 101.06)) else { Issue.record("expected suspicion"); return }
        guard case .seeked = clock.apply(reading(80.06, at: 101.12)) else { Issue.record("expected seek"); return }
        expect(clock.position(at: 101.12), near: 80.06)
    }

    @Test func pauseFreezesAndResumeContinues() {
        var clock = playing()
        #expect(clock.apply(reading(10.8, at: 101, .paused, took: 0.4)) == .paused)
        expect(clock.position(at: 8000), near: 10.8)
        #expect(clock.time(ofPosition: 20) == nil)
        #expect(clock.apply(reading(10.8, at: 8000, .paused)) == .steady(0))
        #expect(clock.apply(reading(10.9, at: 8001)) == .resumed)
        expect(clock.position(at: 8002), near: 11.9)
    }

    @Test func seekWhilePausedMovesAtOnce() {
        var clock = playing()
        clock.apply(reading(10.8, at: 101, .paused))
        guard case .seeked = clock.apply(reading(50, at: 102, .paused)) else { Issue.record("expected seek"); return }
        expect(clock.position(at: 103), near: 50)
    }

    @Test func slowAnswerDoesNotMoveTheClock() {
        var clock = playing()
        #expect(clock.apply(reading(11.2, at: 101, took: 0.08)) == .tooSlow)
        expect(clock.position(at: 101), near: 11)
    }

    @Test func newTrackDropsTheOldPosition() {
        var clock = playing(from: 180)
        #expect(clock.apply(reading(0.2, at: 101, track: "b")) == .trackChanged)
        #expect(clock.trackID == "b")
        expect(clock.position(at: 102), near: 1.2)
    }

    @Test func newTrackWithASlowAnswerHasNoPositionYet() {
        var clock = playing(from: 180)
        #expect(clock.apply(reading(0.2, at: 101, track: "b", took: 0.2)) == .trackChanged)
        #expect(clock.position(at: 101) == nil)
        #expect(clock.needsReading)
        clock.apply(reading(0.5, at: 101.3, track: "b"))
        expect(clock.position(at: 101.3), near: 0.5)
    }

    @Test func bufferingHoldsThePosition() {
        var clock = playing()
        #expect(clock.apply(reading(10.02, at: 101)) == .stalled)
        #expect(clock.isStalled)
        expect(clock.position(at: 105), near: 10.02)
        #expect(clock.time(ofPosition: 20) == nil)
        #expect(clock.apply(reading(10.02, at: 102)) == .stalled)
        #expect(clock.apply(reading(10.7, at: 103)) == .resumed)
        expect(clock.position(at: 104), near: 11.7)
    }

    /// Standing still looks like a seek backwards at first, and must not be taken for one over and over.
    @Test func bufferingIsNotMistakenForASeek() {
        var clock = playing()
        clock.apply(reading(11, at: 101))
        guard case .suspectedSeek = clock.apply(reading(11.3, at: 102)) else { Issue.record("expected doubt"); return }
        #expect(clock.apply(reading(11.3, at: 102.06)) == .stalled)
        expect(clock.position(at: 104), near: 11.3)
        #expect(clock.apply(reading(11.3, at: 102.31)) == .stalled)
        #expect(clock.apply(reading(11.5, at: 102.56)) == .resumed)
        expect(clock.position(at: 103.56), near: 12.5)
    }

    /// Even if the second reading comes very soon after the first.
    @Test(arguments: [0.02, 0.06, 0.3]) func aRealSeekIsNotMistakenForBuffering(after wait: Double) {
        for target in [2.0, 60] {
            var clock = playing()
            guard case .suspectedSeek = clock.apply(reading(target, at: 101)) else { Issue.record("expected doubt"); return }
            guard case .seeked = clock.apply(reading(target + wait + 0.004, at: 101 + wait)) else { Issue.record("expected seek"); return }
        }
    }

    @Test func quickReadingsAreNotMistakenForBuffering() {
        var clock = playing()
        for step in 1...20 {
            let time = Double(step) * 0.04
            guard case .steady = clock.apply(reading(10 + time, at: 100 + time)) else { Issue.record("not steady at \(time)"); return }
        }
    }

    @Test func repeatingTheSongLooksLikeASeekToTheStart() {
        var clock = playing(from: 199.5)
        clock.apply(reading(0.4, at: 100.9))
        guard case .seeked = clock.apply(reading(0.46, at: 100.96)) else { Issue.record("expected seek"); return }
        expect(clock.position(at: 101.5), near: 1.0)
    }

    @Test func stoppingForgetsEverything() {
        var clock = playing()
        #expect(clock.apply(reading(0, at: 101, .stopped, track: "")) == .stopped)
        #expect(clock.position(at: 101) == nil)
        #expect(clock.trackID == nil)
        #expect(!clock.needsReading)
    }
}
