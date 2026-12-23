import LyricsCore
import Testing

/// A player that changes songs at chosen questions. Its position names the song it was really taken from.
private final class ChangingPlayer {
    struct NoAnswer: Error {}

    var song: String?
    var time = 100.0
    /// What happens right before a question, counted from 1.
    var changes: [Int: String?] = [:]
    var failsAt: Int?
    private(set) var questions = 0

    init(_ song: String?) { self.song = song }

    private func question() throws(NoAnswer) {
        questions += 1
        time += 0.001
        if let change = changes[questions] { song = change }
        if questions == failsAt { throw NoAnswer() }
    }

    func read(_ check: inout SongCheck) throws(NoAnswer) -> SongCheck.Outcome<String?> {
        try check.read(song: { () throws(NoAnswer) in try question(); return song },
                       position: { () throws(NoAnswer) in try question(); return song }, now: { time })
    }

    /// The song that was named, after checking that the position is from the same one.
    func song(from check: inout SongCheck) throws -> String? {
        guard case .fits(let trackID, let source, let askedAt, let answeredAt) = try read(&check) else { return nil }
        #expect(source == trackID)
        #expect(answeredAt - askedAt < 0.0015)
        return trackID
    }
}

struct SongCheckTests {
    @Test func asksForTheSongOnlyOnceWhenItWasJustNamed() throws {
        var check = SongCheck()
        let player = ChangingPlayer("a")
        #expect(try player.song(from: &check) == "a")
        #expect(player.questions == 3)
        player.time += 1
        #expect(try player.song(from: &check) == "a")
        #expect(player.questions == 5)
    }

    @Test func asksTwiceAgainAfterALongPause() throws {
        var check = SongCheck()
        let player = ChangingPlayer("a")
        _ = try player.read(&check)
        player.time += 2.1
        _ = try player.read(&check)
        #expect(player.questions == 6)
    }

    /// The song may change right before any question of either reading.
    @Test(arguments: 1...9) func neverMixesTwoSongs(changeAt question: Int) throws {
        var check = SongCheck()
        let player = ChangingPlayer("a")
        player.changes = [question: "b"]
        for _ in 1...3 {
            _ = try player.song(from: &check)
            player.time += 1
        }
        #expect(try player.song(from: &check) == "b")
    }

    @Test func givesUpIfTheSongKeepsChanging() throws {
        var check = SongCheck()
        let player = ChangingPlayer("a")
        player.changes = [3: "b", 5: "c"]
        guard case .changed = try player.read(&check) else { Issue.record("fits"); return }
    }

    @Test func noticesThatNothingIsLoaded() throws {
        var check = SongCheck()
        let player = ChangingPlayer(nil)
        guard case .nothingLoaded = try player.read(&check) else { Issue.record("fits"); return }

        player.song = "a"
        #expect(try player.song(from: &check) == "a")
        player.song = nil
        guard case .nothingLoaded = try player.read(&check) else { Issue.record("fits"); return }
    }

    @Test func trustsNothingAfterAFailure() throws {
        var check = SongCheck()
        let player = ChangingPlayer("a")
        _ = try player.read(&check)
        player.failsAt = 4
        #expect(throws: ChangingPlayer.NoAnswer.self) { try player.read(&check) }
        _ = try player.read(&check)
        #expect(player.questions == 7)
    }
}
