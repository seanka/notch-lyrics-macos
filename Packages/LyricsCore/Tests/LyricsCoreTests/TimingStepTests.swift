import Testing
@testable import LyricsCore

struct TimingStepTests {
    @Test(arguments: [TimingStep.normal, TimingStep.fine]) func thereAndBackEndsAtExactlyZero(step: Double) {
        var value = 0.0
        for _ in 0..<40 { value = TimingStep.move(value, by: step, upTo: 30) }
        #expect(abs(value - 40 * step) < 1e-9)
        for _ in 0..<40 { value = TimingStep.move(value, by: -step, upTo: 30) }
        #expect(value == 0 && value.sign == .plus)
        #expect(TimingStep.move(step, by: -step, upTo: 30).sign == .plus)
    }

    /// Before, one press was 0.05 s per output and 0.1 s per song.
    @Test func everyValueFromBeforeIsStillReached() {
        for old in (-300...300).map({ Double($0) / 10 }) + (-20...20).map({ Double($0) * 0.05 }) {
            for step in [TimingStep.normal, TimingStep.fine] where abs(old) + step <= 30 {
                let back = TimingStep.move(TimingStep.move(old, by: step, upTo: 30), by: -step, upTo: 30)
                #expect(abs(back - old) < 1e-12)
            }
        }
    }

    @Test func itStopsAtTheLimitAndComesBack() {
        #expect(TimingStep.move(0.9, by: 0.25, upTo: TimingStep.farthestOnOutput) == 1)
        #expect(TimingStep.move(1, by: 0.25, upTo: TimingStep.farthestOnOutput) == 1)
        #expect(TimingStep.move(1, by: -0.25, upTo: TimingStep.farthestOnOutput) == 0.75)
        #expect(TimingStep.move(-29.9, by: -0.25, upTo: TimingStep.farthestInSong) == -30)
    }
}
