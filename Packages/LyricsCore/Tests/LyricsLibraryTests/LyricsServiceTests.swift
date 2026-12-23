import Foundation
import LyricsCore
import Testing
@testable import LyricsLibrary

struct LyricsServiceTests {
    private let track = Song.track()

    // MARK: Order of asking

    @Test func aGoodExactAnswerNeedsNoSearch() async {
        let bench = Bench()
        bench.web.exact = [Song.record(1, words: 10)]
        #expect(await bench.play(track).summary == ["1 document"])
        #expect(bench.web.paths == ["get"])
    }

    @Test func searchesWithACleanTitleIfThereIsNoExactAnswer() async {
        let bench = Bench()
        let film = Song.track(title: "Quiet Lamp - From \"Boats!\"")
        bench.web.found = [Song.record(2, for: Song.track(title: "Quiet Lamp"), lines: 10)]
        #expect(await bench.play(film).summary == ["2 lines"])
        #expect(bench.web.paths == ["get", "search"])
        #expect(bench.web.asked[1].query == ["track_name": "Quiet Lamp", "artist_name": "Lamp"])
    }

    @Test func searchCanFindWordTimesThatTheExactAnswerLacks() async {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 10)]
        bench.web.found = [Song.record(2, album: "Hits", words: 10)]
        #expect(await bench.play(track).summary == ["2 document"])
    }

    @Test func aRecordForAnotherVersionIsNotShown() async throws {
        let bench = Bench()
        bench.web.found = [Song.record(2, for: Song.track(title: "Quiet Lamp 1 (Live)"), lines: 10)]
        let news = await bench.play(track)
        #expect(news.summary == ["not found"])
        guard case .answer(let answer) = news[0] else { return }
        #expect(answer.explanation == "1 record found, none fits: 1 another version")
    }

    /// The sung lyrics of "Die With A Smile" are filed under "Die With A Smile - Instrumental Acoustic".
    @Test func aTitleThatSaysInstrumentalIsBelieved() async {
        let bench = Bench()
        let silent = Song.track(title: "Quiet Lamp - Instrumental Acoustic")
        bench.web.exact = [Song.record(1, for: silent, words: 10)]
        #expect(await bench.play(silent).summary == ["instrumental"])
        #expect(bench.web.asked.isEmpty)
        // Not if the word belongs to the song.
        let sung = Song.track(2, title: "Instrumental Boats")
        bench.web.exact = [Song.record(2, for: sung, words: 10)]
        #expect(await bench.play(sung).summary == ["2 document"])
    }

    // MARK: Skipping

    /// The last of ten songs is the only one that is asked for.
    @Test func skippingTenSongsSendsNoMoreThanTwoRequests() async throws {
        let bench = Bench(startsAfter: .milliseconds(300))
        bench.web.exact = (1...10).map { Song.record($0, for: Song.track($0), lines: 10) }
        let news = Reports()
        for number in 1...10 {
            let track = Song.track(number)
            let playing = Task { await bench.service.follow(track.id, details: { track }, report: { news.add($0) }) }
            if number < 10 {
                try await Task.sleep(for: .milliseconds(20))
                playing.cancel()
            } else {
                await playing.value
            }
        }
        #expect(bench.web.paths == ["get", "search"])
        #expect(Set(bench.web.asked.map { $0.query["track_name"] }) == ["Quiet Lamp 10"])
        #expect(news.all.summary == ["10 lines"])
    }

    @Test func theWaitBeforeTheFirstRequestIsOneSecond() {
        #expect(LyricsService.Pace().startsAfter == .seconds(1))
        #expect(LyricsService.Pace().retries == [.seconds(5), .seconds(15), .seconds(60)])
    }

    /// Slower skipping: every song plays long enough for its first request, but not for its search.
    @Test func aSongThatIsGoneIsNotSearchedFor() async throws {
        let bench = Bench()
        bench.web.takes = .milliseconds(60)
        bench.web.exact = [Song.record(1, lines: 10)]
        bench.web.found = [Song.record(2, album: "Hits", words: 10)]
        let news = Reports()
        let track = track
        let playing = Task { await bench.service.follow(track.id, details: { track }, report: { news.add($0) }) }
        try await Task.sleep(for: .milliseconds(30))
        playing.cancel()
        await playing.value
        #expect(bench.web.paths == ["get"])
        #expect(news.all.isEmpty)
        #expect(bench.store.song(track.id) == nil, "half an answer must not be saved")

        // When the song comes back, only the search is missing.
        #expect(await bench.play(track).summary == ["2 document"])
        #expect(bench.web.paths == ["get", "search"])
    }

    @Test func aFinishedAnswerIsSavedEvenIfTheSongHasChanged() async throws {
        let bench = Bench()
        bench.web.takes = .milliseconds(60)
        bench.web.exact = [Song.record(1, words: 10)]
        let news = Reports()
        let track = track
        let playing = Task { await bench.service.follow(track.id, details: { track }, report: { news.add($0) }) }
        try await Task.sleep(for: .milliseconds(30))
        playing.cancel()
        await playing.value
        #expect(news.all.isEmpty)
        #expect(bench.store.song(track.id)?.record?.id == 1)
    }

    // MARK: Saving

    @Test func aSongLookedUpBeforeWorksWithoutANetwork() async {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 12, words: 10)]
        await bench.play(track)

        let offline = FakeWeb()
        offline.error = URLError(.notConnectedToInternet)
        let service = bench.relaunched(with: offline)
        let news = await Bench.play(track, on: service)
        #expect(news.summary == ["1 document"])
        #expect(offline.asked.isEmpty)
        // A new song says that it could not be looked up, and that is not saved as "not found".
        let other = Song.track(2)
        let trying = Task { await Bench.play(other, on: service) }
        try? await Task.sleep(for: .milliseconds(50))
        trying.cancel()
        #expect(await trying.value.summary.allSatisfy { $0 == "failed" })
        #expect(bench.store.song(other.id) == nil)
    }

    @Test func theWholeRecordIsSavedWithItsDate() async throws {
        let bench = Bench()
        let record = Song.record(1, lines: 12, words: 10)
        bench.web.exact = [record]
        await bench.play(track)
        let saved = try #require(bench.store.song(track.id))
        #expect(saved.record == record)
        #expect(saved.track == track)
        #expect(saved.checkedAt == bench.calendar.now)
        #expect(saved.reasons.first == "same title, artist and version")
        #expect(bench.store.allSongs() == [saved])
    }

    @Test func triesAgainAfterAFailure() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, words: 10)]
        bench.web.busyAnswers = [(500, nil), (500, nil)]
        #expect(await bench.play(track).summary == ["failed", "failed", "1 document"])
    }

    @Test(arguments: [(SavedSong.Outcome.notFound, 1, 1), (.notFound, 2, 7), (.notFound, 3, 30), (.notFound, 9, 30), (.notSynced, 1, 1), (.instrumental, 0, 180)])
    func howLongAnAnswerIsGood(outcome: SavedSong.Outcome, misses: Int, days: Int) {
        let calendar = Calendar()
        let song = SavedSong(track: track, checkedAt: calendar.now, outcome: outcome, misses: misses)
        calendar.pass(days: Double(days) - 0.01)
        #expect(!LyricsService.isDue(song, at: calendar.now))
        calendar.pass(days: 0.02)
        #expect(LyricsService.isDue(song, at: calendar.now))
    }

    @Test(arguments: [([RecordPicker.Doubt.linesOnly], 30), ([.timingsDiffer, .otherAlbum], 30), ([.otherAlbum], 180), ([], 180)])
    func weakLyricsAreCheckedSooner(doubts: [RecordPicker.Doubt], days: Int) {
        let calendar = Calendar()
        let song = SavedSong(track: track, checkedAt: calendar.now, outcome: .found, doubts: doubts)
        calendar.pass(days: Double(days) - 0.01)
        #expect(!LyricsService.isDue(song, at: calendar.now))
        calendar.pass(days: 0.02)
        #expect(LyricsService.isDue(song, at: calendar.now))
    }

    @Test func notFoundIsAskedAgainAfterADayThenAWeekThenAMonth() async {
        let bench = Bench()
        for days in [1.0, 7, 30, 30] {
            #expect(await bench.play(track).summary == ["not found"])
            let count = bench.web.asked.count
            bench.calendar.pass(days: days - 0.1)
            #expect(await bench.play(track).summary == ["not found"])
            #expect(bench.web.asked.count == count, "asked too early")
            bench.calendar.pass(days: 0.2)
        }
        bench.web.exact = [Song.record(1, words: 10)]
        #expect(await bench.play(track).summary == ["1 document"])
    }

    @Test func aBetterVersionIsUsedFromTheNextPlay() async {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 10)]
        await bench.play(track)
        bench.calendar.pass(days: 31)
        bench.web.found = [Song.record(2, words: 10)]
        #expect(await bench.play(track).summary == ["1 lines"], "nothing changes in the middle of a song")
        #expect(await bench.play(track).summary == ["2 document"])
    }

    @Test func aFailedCheckKeepsWhatIsThere() async {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 10)]
        await bench.play(track)
        bench.calendar.pass(days: 31)
        bench.web.error = URLError(.timedOut)
        #expect(await bench.play(track).summary == ["1 lines"])
        // LRCLIB answers again but has nothing any more.
        bench.web.error = nil
        bench.web.exact = []
        #expect(await bench.play(track).summary == ["1 lines"])
        #expect(await bench.play(track).summary == ["1 lines"])
        #expect(bench.store.song(track.id)?.checkedAt == bench.calendar.now)
    }

    @Test func aDamagedFileIsLookedUpAgain() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, words: 10)]
        await bench.play(track)
        let file = try #require(FileManager.default.contentsOfDirectory(at: bench.folder.appending(path: "lyrics"), includingPropertiesForKeys: nil).first)
        try Data("{".utf8).write(to: file)
        #expect(await bench.play(track).summary == ["1 document"])
        #expect(bench.web.asked.count == 2)
    }

    // MARK: "Look up new songs online"

    @Test func nothingIsSentWhileLookingUpIsOff() async {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 10), Song.record(2, for: Song.track(2), words: 10)]
        await bench.play(track)
        let count = bench.web.asked.count
        await bench.service.allowLookups(false)
        #expect(await bench.play(Song.track(2)).summary == ["off"])
        // Saved songs still work, and are not checked again.
        bench.calendar.pass(days: 400)
        #expect(await bench.play(track).summary == ["1 lines"])
        let service = bench.relaunched()
        await service.allowLookups(false)
        await #expect(throws: LRCLIB.Failure.notAllowed) { _ = try await service.nextVersion(for: track.id) }
        #expect(bench.web.asked.count == count)
        await bench.service.allowLookups(true)
        #expect(await bench.play(Song.track(2)).summary == ["2 document"])
    }

    // MARK: "Wrong lyrics"

    @Test func wrongLyricsOffersTheOtherTimingAndThenOtherRecords() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 17, words: 10)]
        bench.web.found = [Song.record(2, lines: 10), Song.record(3, lines: 13)]
        let first = await bench.play(track)
        #expect(first.summary == ["1 document"])
        guard case .answer(let answer) = first[0] else { return }
        #expect(answer.found?.isUnsure == true)

        let second = try #require(await bench.service.nextVersion(for: track.id))
        #expect(second.summary == "1 lines")
        #expect(second.found?.isUnsure == false, "the user has decided")
        #expect(bench.web.paths == ["get"], "the other timing needs no request")
        // Record 2 has the same times as the first choice, so it would change nothing.
        #expect(try await bench.service.nextVersion(for: track.id)?.summary == "3 lines")
        #expect(try await bench.service.nextVersion(for: track.id)?.summary == nil)
        #expect(bench.web.paths == ["get", "search"])
        // The last one stays until the user decides otherwise.
        #expect(await bench.play(track).summary == ["3 lines"])
    }

    @Test func theUsersChoiceSurvivesARelaunchAndEveryCheck() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 17, words: 10)]
        await bench.play(track)
        _ = try await bench.service.nextVersion(for: track.id)
        bench.calendar.pass(days: 400)
        let offline = FakeWeb()
        offline.error = URLError(.notConnectedToInternet)
        #expect(await Bench.play(track, on: bench.relaunched(with: offline)).summary == ["1 lines"])
        #expect(offline.asked.isEmpty)
    }

    @Test func goingBackToTheAppsChoiceNeedsNoRequest() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, words: 10)]
        bench.web.found = [Song.record(3, lines: 13)]
        await bench.play(track)
        #expect(try await bench.service.nextVersion(for: track.id)?.summary == "3 lines")
        let count = bench.web.asked.count
        #expect(await bench.service.useOwnChoice(for: track.id)?.summary == "1 document")
        #expect(bench.web.asked.count == count)
    }

    @Test func aScriptIsRememberedForTheArtist() async throws {
        let bench = Bench()
        let idol = Song.track(1, title: "Idol", artist: "YOASOBI")
        bench.web.exact = [Song.record(1, for: idol, words: 10)]
        bench.web.found = [Song.record(2, for: idol, lines: 10, texts: Song.japanese)]
        #expect(await bench.play(idol).summary == ["1 document"])
        #expect(try await bench.service.nextVersion(for: idol.id)?.summary == "2 lines")

        // Another song by the same artist, after a relaunch.
        let next = Song.track(2, title: "Racing", artist: "Yoasobi")
        bench.web.exact = [Song.record(11, for: next, words: 10)]
        bench.web.found = [Song.record(12, for: next, lines: 10, texts: Song.japanese)]
        let service = bench.relaunched()
        #expect(await Bench.play(next, on: service).summary == ["12 lines"])

        // Undoing it in the first song forgets it.
        #expect(await service.useOwnChoice(for: idol.id)?.summary == "1 document")
        #expect(try bench.store.loadCorrections().artists.isEmpty)
    }

    @Test func hidingOneSong() async {
        let bench = Bench()
        bench.web.exact = [Song.record(1, words: 10)]
        await bench.play(track)
        await bench.service.hide(track.id)
        #expect(await Bench.play(track, on: bench.relaunched()).summary == ["hidden"])
        #expect(await bench.service.useOwnChoice(for: track.id)?.summary == "1 document")
    }

    @Test func anInstrumentalCanBeCorrected() async throws {
        let bench = Bench()
        var silent = Song.record(1)
        silent.instrumental = true
        bench.web.exact = [silent]
        bench.web.found = [Song.record(2, lines: 10)]
        #expect(await bench.play(track).summary == ["instrumental"])
        #expect(try await bench.service.nextVersion(for: track.id)?.summary == "2 lines")
    }

    // MARK: Timing per song

    @Test func aShiftBelongsToTheVersionItWasMadeFor() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 17, words: 10)]
        await bench.play(track)
        for _ in 0..<3 { await bench.service.shift(track.id, by: 0.1) }
        #expect(await bench.service.shift(track.id, by: -0.1) == 0.2)

        #expect(try await bench.service.nextVersion(for: track.id)?.found?.shift == 0)
        #expect(await bench.service.shift(track.id, by: -0.1) == -0.1)
        #expect(await bench.service.useOwnChoice(for: track.id)?.found?.shift == 0.2)

        let service = bench.relaunched()
        guard case .answer(let answer) = await Bench.play(track, on: service)[0] else { return }
        #expect(answer.found?.shift == 0.2)
        for _ in 0..<2 { await service.shift(track.id, by: -0.1) }
        #expect(try bench.store.loadCorrections().songs[track.id]?.shifts.count == 1, "zero is not stored")
    }

    /// Files from before hold steps of 0.1 s.
    @Test func aSavedShiftStaysExactlyAsItIs() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 10)]
        await bench.play(track)
        await bench.service.shift(track.id, by: 0.3)
        guard case .answer(let answer) = await Bench.play(track, on: bench.relaunched())[0] else { return }
        #expect(answer.found?.shift == 0.3)
        let service = bench.relaunched()
        #expect(await service.shift(track.id, by: TimingStep.normal) == 0.55)
        #expect(await service.shift(track.id, by: -TimingStep.normal) == 0.3)
    }

    @Test func aVersionTunedByEarIsNotReplaced() async {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 10)]
        await bench.play(track)
        await bench.service.shift(track.id, by: 0.1)
        bench.calendar.pass(days: 400)
        let count = bench.web.asked.count
        await bench.play(track)
        #expect(bench.web.asked.count == count)
    }

    /// The check for better lyrics takes a moment, so the user corrects the old ones after it as well as before.
    @Test(arguments: [true, false])
    func aTimingChangedDuringTheCheckIsNotLost(comesFirst: Bool) async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 10)]
        await bench.play(track)
        bench.calendar.pass(days: 31)
        bench.web.found = [Song.record(2, words: 10)]
        if comesFirst {
            bench.web.takes = .milliseconds(60)
            let track = track
            let playing = Task { await bench.play(track) }
            try await Task.sleep(for: .milliseconds(30))
            #expect(await bench.service.shift(track.id, by: 0.25) == 0.25)
            #expect(await playing.value.summary == ["1 lines"])
        } else {
            #expect(await bench.play(track).summary == ["1 lines"])
            #expect(await bench.service.shift(track.id, by: 0.25) == 0.25)
        }
        let count = bench.web.asked.count
        for service in [bench.service, bench.relaunched()] {
            guard case .answer(let answer) = await Bench.play(track, on: service)[0] else { return }
            #expect(answer.summary == "1 lines" && answer.found?.shift == 0.25)
        }
        #expect(bench.web.asked.count == count, "a version tuned by ear is not checked again")
    }

    @Test func otherLyricsChosenDuringTheCheckAreNotLost() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 10)]
        await bench.play(track)
        bench.calendar.pass(days: 31)
        bench.web.found = [Song.record(2, words: 17), Song.record(3, lines: 17, texts: Song.words.reversed())]
        #expect(await bench.play(track).summary == ["1 lines"])
        // "Wrong Lyrics" is about the lyrics on the shelf, so the better ones are among those on offer.
        #expect(try await bench.service.nextVersion(for: track.id)?.summary == "2 document")
        #expect(try await bench.service.nextVersion(for: track.id)?.summary == "3 lines")
        #expect(await bench.play(track).summary == ["3 lines"])
        #expect(await Bench.play(track, on: bench.relaunched()).summary == ["3 lines"])
    }

    // MARK: Corrections and trouble

    /// "Clear Saved Lyrics" keeps the corrections, and LRCLIB does not have the chosen record just then.
    @Test func aChosenRecordThatIsGoneIsNotForgotten() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, words: 10)]
        bench.web.found = [Song.record(2, lines: 17, texts: Song.words.reversed())]
        await bench.play(track)
        #expect(try await bench.service.nextVersion(for: track.id)?.summary == "2 lines")
        await bench.service.shift(track.id, by: 0.25)
        try await bench.service.clear(corrections: false)

        let chosen = bench.web.found
        bench.web.found = []
        let service = bench.relaunched()
        #expect(await Bench.play(track, on: service).summary == ["1 document"], "the app's own choice until then")
        #expect(try bench.store.loadCorrections().songs[track.id]?.choice?.recordID == 2)

        // Not asked for at every play, but once a day.
        let count = bench.web.asked.count
        #expect(await Bench.play(track, on: service).summary == ["1 document"])
        #expect(bench.web.asked.count == count)
        bench.web.found = chosen
        bench.calendar.pass(days: 1.1)
        #expect(await Bench.play(track, on: service).summary == ["1 document"], "nothing changes in the middle of a song")
        #expect(bench.web.paths.last == "get/2")
        guard case .answer(let answer) = await Bench.play(track, on: service)[0] else { return }
        #expect(answer.summary == "2 lines" && answer.found?.shift == 0.25)
        #expect(bench.store.song(track.id)?.missingChoice == nil)
    }

    @Test func aMissingChoiceIsNotAskedForAgainOnceTheUserGivesItUp() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, words: 10)]
        bench.web.found = [Song.record(2, lines: 17, texts: Song.words.reversed())]
        await bench.play(track)
        _ = try await bench.service.nextVersion(for: track.id)
        try await bench.service.clear(corrections: false)
        bench.web.found = []
        let service = bench.relaunched()
        await Bench.play(track, on: service)
        #expect(await service.useOwnChoice(for: track.id)?.summary == "1 document")
        for _ in 0..<2 {
            bench.calendar.pass(days: 1.1)
            await Bench.play(track, on: service)
        }
        #expect(bench.web.paths.count { $0 == "get/2" } == 1)
        #expect(bench.store.song(track.id)?.missingChoice == nil)
    }

    @Test func correctionsThatCannotBeSavedAreReportedAndSavedLater() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, words: 10)]
        let news = Locked<[StorageNews]>([])
        var pace = LyricsService.Pace()
        pace.startsAfter = .milliseconds(1)
        pace.savesAgainAfter = .milliseconds(50)
        let service = LyricsService(store: bench.store, web: bench.web.web(), pace: pace, now: { bench.calendar.now },
                                    onStorage: { new in news.with { $0.append(new) } })
        await Bench.play(track, on: service)
        // A folder in which nothing can be written, as on a full disk.
        let folder = bench.folder.path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        await service.shift(track.id, by: 0.25)
        try await Task.sleep(for: .milliseconds(180))
        #expect(news.with(\.self) == [.correctionsNotSaved], "told once, not at every attempt")
        #expect(await service.known(track.id)?.answer.found?.shift == 0.25)

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
        for _ in 0..<100 where news.with(\.count) < 2 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(news.with(\.self) == [.correctionsNotSaved, .correctionsSaved])
        #expect(try bench.store.loadCorrections().songs[track.id]?.shifts.values.first == 0.25)
    }

    /// As version 0.8 writes it. No later version may lose what is in here, so never change this text.
    @Test func correctionsOfEarlierVersionsCanBeRead() throws {
        let bench = Bench()
        let file = """
        {"artists":{"lamp":"latin"},"songs":{"spotify:track:1":{"choice":{"fingerprint":"abc","recordID":2,"source":"lines"},\
        "isHidden":false,"seen":["abc","def"],"shifts":{"abc":-0.25}},"spotify:track:2":{"isHidden":true,"seen":[],"shifts":{}}}}
        """
        try FileManager.default.createDirectory(at: bench.folder, withIntermediateDirectories: true)
        try Data(file.utf8).write(to: bench.folder.appending(path: "corrections.json"))
        let corrections = try bench.store.loadCorrections()
        #expect(corrections.songs["spotify:track:1"]?.choice?.recordID == 2)
        #expect(corrections.songs["spotify:track:1"]?.shifts == ["abc": -0.25])
        #expect(corrections.songs["spotify:track:2"]?.isHidden == true)
        #expect(corrections.artists == ["lamp": .latin])
    }

    // MARK: "Clear saved lyrics"

    @Test func clearingKeepsCorrectionsUnlessToldOtherwise() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 17, words: 10)]
        await bench.play(track)
        _ = try await bench.service.nextVersion(for: track.id)
        let logs = bench.folder.appending(path: "logs")
        try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)

        try await bench.service.clear(corrections: false)
        #expect(bench.store.songCount == 0)
        #expect(FileManager.default.fileExists(atPath: logs.path), "only lyrics are deleted")
        // The user's choice is fetched again by its ID.
        #expect(await Bench.play(track, on: bench.relaunched()).summary == ["1 lines"])
        #expect(bench.web.paths.last == "get/1")

        try await bench.service.clear(corrections: true)
        #expect(await Bench.play(track, on: bench.relaunched()).summary == ["1 document"])
    }

    @Test func theSongThatIsPlayingCanStillBeCorrectedAfterClearing() async throws {
        let bench = Bench()
        bench.web.exact = [Song.record(1, lines: 17, words: 10)]
        await bench.play(track)
        try await bench.service.clear(corrections: false)
        #expect(await bench.service.shift(track.id, by: 0.1) == 0.1)
        #expect(try await bench.service.nextVersion(for: track.id)?.summary == "1 lines")
    }

    @Test func correctionsThatCannotBeReadAreKeptAside() async throws {
        let bench = Bench()
        let file = bench.folder.appending(path: "corrections.json")
        try FileManager.default.createDirectory(at: bench.folder, withIntermediateDirectories: true)
        try Data("not JSON".utf8).write(to: file)
        let news = Locked<[StorageNews]>([])
        let service = LyricsService(store: bench.store, web: bench.web.web(), onStorage: { new in news.with { $0.append(new) } })
        #expect(news.with(\.self) == [.correctionsNotRead])
        await service.hide(track.id)
        let names = try FileManager.default.contentsOfDirectory(atPath: bench.folder.path).sorted()
        #expect(names.count == 2 && names[0].hasPrefix("corrections-unreadable-"))
        #expect(try Data(contentsOf: bench.folder.appending(path: names[0])) == Data("not JSON".utf8))
    }
}
