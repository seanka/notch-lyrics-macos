import Testing
@testable import LyricsCore

struct MovementCountTests {
    private typealias Entry = MovementCount.Entry

    private func shelf(_ open: Bool, _ reason: String, at seconds: Double) -> Entry {
        Entry("shelf", at: seconds, open: open, reason: reason)
    }

    private func count(_ entries: [Entry]) -> MovementCount {
        var count = MovementCount()
        count.add(entries)
        return count
    }

    /// Two songs with one long break, then nothing.
    private var twoSongs: [Entry] {
        [
            Entry("start", at: 0), shelf(false, "lookingUp", at: 10), Entry("music", at: 10, playing: true),
            shelf(false, "long break", at: 11), shelf(true, "line", at: 20),
            shelf(false, "long break", at: 60), shelf(true, "line", at: 80),
            Entry("song", at: 200, skipped: false), shelf(false, "lookingUp", at: 200),
            shelf(false, "long break", at: 200.1), shelf(true, "line", at: 210),
            shelf(false, "long break", at: 390), Entry("music", at: 400, playing: false), Entry("saved", at: 4000),
        ]
    }

    @Test func countsEveryMovementOfTheMusicOnce() {
        let count = count(twoSongs)
        #expect(count.openings == 3)
        #expect(count.closings == 3)
        #expect(count.others == 0)
        #expect(count.listened == 390)
        #expect(abs(count.perHour! - 6 / 390.0 * 3600) < 1e-9)
    }

    @Test(arguments: ["paused", "microphone", "hiddenByUser", "away", "spotifySilent"])
    func whatTheListenerDidIsCountedApart(reason: String) {
        let count = count([
            Entry("music", at: 0, playing: true), shelf(false, "long break", at: 0), shelf(true, "line", at: 10),
            shelf(false, reason, at: 20), shelf(true, "line", at: 30),
        ])
        #expect(count.openings == 1)
        #expect(count.closings == 0)
        #expect(count.others == 2)
    }

    @Test func aPauseInALongBreakLeavesTheNextOpeningToTheMusic() {
        let count = count([
            shelf(false, "paused", at: 0), shelf(false, "long break", at: 5), shelf(true, "line", at: 10),
        ])
        #expect(count.openings == 1)
        #expect(count.others == 0)
    }

    @Test func aSkipExplainsOneClosingAndOneOpening() {
        let count = count([
            shelf(false, "long break", at: 0), shelf(true, "line", at: 10),
            Entry("song", at: 20, skipped: true), shelf(false, "lookingUp", at: 20), shelf(false, "long break", at: 21),
            shelf(true, "line", at: 30), shelf(false, "long break", at: 60),
        ])
        #expect(count.openings == 1)
        #expect(count.closings == 1)
        #expect(count.others == 2)
    }

    @Test func timeInWhichTheMusicCannotMoveTheShelfDoesNotCount() {
        let count = count([
            Entry("music", at: 0, playing: true), shelf(false, "long break", at: 0), shelf(true, "line", at: 10),
            shelf(false, "microphone", at: 100), shelf(true, "line", at: 1100), Entry("saved", at: 1200),
        ])
        #expect(count.listened == 200)
    }

    @Test func anAdvertComesFromTheMusic() {
        let count = count([
            shelf(false, "long break", at: 0), shelf(true, "line", at: 10), shelf(false, "notASong(advert)", at: 20),
        ])
        #expect(count.closings == 1)
    }

    /// Versions before 0.3 wrote only what Spotify announced.
    @Test func readsLogsOfEarlierVersions() {
        let count = count([
            Entry("start", at: 0), Entry("spotify opened", at: 0), shelf(false, "paused", at: 1),
            Entry("spotify announcement", at: 100, state: "Playing"), shelf(false, "long break", at: 100),
            shelf(true, "line", at: 110), Entry("song", at: 300), shelf(false, "lookingUp", at: 300),
            shelf(false, "notFound", at: 302), Entry("spotify announcement", at: 400, state: "Paused"),
            Entry("sound output", at: 1000),
        ])
        #expect(count.openings == 1)
        #expect(count.closings == 1)
        #expect(count.listened == 300)
    }

    @Test func severalLogsAddUp() {
        var count = MovementCount()
        count.add(twoSongs)
        count.add(twoSongs)
        #expect(count.byMusic == 12)
        #expect(count.listened == 780)
    }

    @Test func nothingHeardGivesNoRate() {
        #expect(count([Entry("start", at: 0)]).perHour == nil)
    }
}
