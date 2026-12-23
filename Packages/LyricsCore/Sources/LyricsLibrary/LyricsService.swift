import Foundation
import LyricsCore

public struct FoundLyrics: Sendable {
    /// The song they were found for, as Spotify named it.
    public var track: Track
    public var version: LyricsVersion
    /// The record holds two timings that disagree, and the user has not said which one is right.
    public var isUnsure: Bool
    public var isUsersChoice: Bool
    /// Seconds by which the user moved this version. Positive means later.
    public var shift: Double
}

public struct LyricsAnswer: Sendable {
    public enum Content: Sendable {
        case found(FoundLyrics)
        case instrumental, notSynced, notFound
        /// The user does not want lyrics for this song.
        case hiddenByUser
        /// Not known yet, and the user turned looking up off.
        case lookupsOff
    }

    public var content: Content
    /// Why these lyrics, or why none, in plain words. Never any of the lyrics themselves.
    public var explanation: String?
}

public enum LyricsNews: Sendable {
    case answer(LyricsAnswer)
    /// It will be tried again.
    case failed(any Error)
}

/// What happened to the files, for telling the user.
public enum StorageNews: String, Sendable {
    case correctionsNotRead = "corrections could not be read"
    case correctionsNotSaved = "corrections could not be saved"
    /// After an attempt that failed.
    case correctionsSaved = "corrections are saved again"
    case lyricsNotSaved = "lyrics could not be saved"
}

/// Finds the lyrics for a song: the user's own choice first, then what is saved, then LRCLIB.
public actor LyricsService {
    public struct Pace: Sendable {
        /// Skipping through a playlist should not send a request for every song.
        public var startsAfter = Duration.seconds(1)
        /// The wait after each failure in a row. The last one repeats.
        public var retries: [Duration] = [.seconds(5), .seconds(15), .seconds(60)]
        /// The wait before corrections that could not be saved are written again.
        public var savesAgainAfter = Duration.seconds(60)
        public init() {}
    }

    private let store: LyricsStore
    private let web: LRCLIB
    private let pace: Pace
    private let now: @Sendable () -> Date
    private let onStorage: @Sendable (StorageNews) -> Void

    private var corrections = Corrections()
    private var looksUp = true
    private var playing: String?
    /// Counts the songs, so that the end of an earlier play is not taken for the end of this one.
    private var play = 0
    private var running: [String: Task<SavedSong, any Error>] = [:]
    /// Answers to the exact question whose search was not needed any more, because the song had changed.
    private var unfinished: [String: LyricsRecord?] = [:]
    private var latestSearch: (trackID: String, records: [LyricsRecord])?
    /// Songs that could not be written to the disk.
    private var unsaved: [String: SavedSong] = [:]
    /// Better lyrics that were found while the old ones were on the shelf. Saved when the next song starts, because
    /// until then the user can still correct what is shown.
    private var waiting: [SavedSong] = []
    /// Not nil while the corrections are not on the disk.
    private var savingAgain: Task<Void, Never>?

    public init(store: LyricsStore = LyricsStore(folder: LyricsStore.defaultFolder), web: LRCLIB = LRCLIB(), pace: Pace = Pace(),
                now: @escaping @Sendable () -> Date = { .now }, onStorage: @escaping @Sendable (StorageNews) -> Void = { _ in }) {
        self.store = store
        self.web = web
        self.pace = pace
        self.now = now
        self.onStorage = onStorage
        do {
            corrections = try store.loadCorrections()
        } catch {
            onStorage(.correctionsNotRead)
            try? store.setAsideCorrections(at: now())
        }
    }

    /// While this is off, nothing is ever sent.
    public func allowLookups(_ allowed: Bool) async {
        looksUp = allowed
        await web.allow(allowed)
    }

    // MARK: Following what is playing

    /// Reports the lyrics for the song that has just started. Cancel it when the song changes.
    ///
    /// `details` is asked for title, artist, album and length only if a request is needed.
    public func follow(_ trackID: String, details: @Sendable () async -> Track?, report: @Sendable (LyricsNews) async -> Void) async {
        saveWaiting()
        playing = trackID
        play += 1
        let play = play
        await withTaskCancellationHandler {
            await answer(trackID, details: details, report: report)
        } onCancel: {
            Task { await self.stopped(play) }
        }
    }

    private func stopped(_ stopped: Int) {
        if play == stopped { playing = nil }
    }

    private func answer(_ trackID: String, details: @Sendable () async -> Track?, report: @Sendable (LyricsNews) async -> Void) async {
        let known = known(trackID)
        if let known { await report(.answer(known.answer)) }
        guard known?.isDue ?? true else { return }
        guard looksUp else {
            if known == nil { await report(.answer(LyricsAnswer(content: .lookupsOff))) }
            return
        }

        try? await Task.sleep(for: pace.startsAfter)
        var failures = 0
        while !Task.isCancelled {
            guard let track = await details(), track.id == trackID else { return }
            do {
                let song = try await lookUp(track)
                // Something better than the saved lyrics is used from the next play, never in the middle of a song.
                if known == nil, !Task.isCancelled, let answer = answer(from: song) { await report(.answer(answer)) }
                return
            } catch LRCLIB.Failure.notNeeded where playing != trackID {
                return
            } catch LRCLIB.Failure.notAllowed {
                if known == nil { await report(.answer(LyricsAnswer(content: .lookupsOff))) }
                return
            } catch {
                guard !Task.isCancelled, known == nil else { return }
                await report(.failed(error))
                var wait = pace.retries[min(failures, pace.retries.count - 1)]
                if case LRCLIB.Failure.busy(let seconds) = error { wait = .seconds(seconds) }
                try? await Task.sleep(for: wait)
                failures += 1
            }
        }
    }

    // MARK: What is already known

    /// The answer without asking anyone. Nil if LRCLIB has to be asked first. `isDue` means that it should be
    /// checked again, although it can be used now.
    func known(_ trackID: String) -> (answer: LyricsAnswer, isDue: Bool)? {
        let correction = corrections.songs[trackID]
        if correction?.isHidden == true { return (LyricsAnswer(content: .hiddenByUser), false) }
        guard let song = song(trackID), let answer = answer(from: song) else { return nil }

        let isDue = Self.isDue(song, at: now())
        switch answer.content {
        case .notFound, .notSynced:
            return isDue ? nil : (answer, false)
        case .found where isCorrected(song) && song.missingChoice == nil:
            // The user has checked this version by ear.
            return (answer, false)
        default:
            return (answer, isDue)
        }
    }

    /// Whether the user chose the version that is shown, or changed its timing.
    private func isCorrected(_ song: SavedSong) -> Bool {
        guard let shown = shown(in: song) else { return false }
        return shown.isUsersChoice || corrections.songs[song.track.id]?.shifts[shown.version.fingerprint] != nil
    }

    static func isDue(_ song: SavedSong, at now: Date) -> Bool {
        let days = switch song.outcome {
        case _ where song.missingChoice != nil: 1
        case .notFound, .notSynced: [1, 7, 30][min(max(song.misses, 1), 3) - 1]
        case .found: song.doubts.contains(.linesOnly) || song.doubts.contains(.timingsDiffer) ? 30 : 180
        case .instrumental: 180
        }
        return now.timeIntervalSince(song.checkedAt) >= Double(days) * 86_400
    }

    private func song(_ trackID: String) -> SavedSong? {
        unsaved[trackID] ?? store.song(trackID)
    }

    /// The version to show, and whether the user chose it.
    private func shown(in song: SavedSong) -> (version: LyricsVersion, isUnsure: Bool, isUsersChoice: Bool)? {
        if let choice = corrections.songs[song.track.id]?.choice {
            let record = [song.preferredRecord, song.record].compactMap(\.self).first { $0.id == choice.recordID }
            if let version = record.flatMap({ Self.version(choice.source, in: $0) }) { return (version.version, false, true) }
            // Has to be asked for, unless LRCLIB has just said that it is gone.
            guard song.missingChoice == choice.recordID else { return nil }
        }
        guard song.outcome == .found, let record = song.record, let source = song.source else { return nil }
        return Self.version(source, in: record).map { ($0.version, $0.isUnsure, false) }
    }

    private static func version(_ source: LyricsVersion.Source, in record: LyricsRecord) -> (version: LyricsVersion, isUnsure: Bool)? {
        guard let timings = RecordPicker.timings(in: record) else { return nil }
        return [timings.main, timings.other].compactMap(\.self).first { $0.source == source }.map { ($0, timings.isUnsure) }
    }

    /// Nil if the record that is needed is not there.
    private func answer(from song: SavedSong) -> LyricsAnswer? {
        let correction = corrections.songs[song.track.id]
        if let shown = shown(in: song) {
            let lyrics = FoundLyrics(track: song.track, version: shown.version, isUnsure: shown.isUnsure, isUsersChoice: shown.isUsersChoice,
                                     shift: correction?.shifts[shown.version.fingerprint] ?? 0)
            return LyricsAnswer(content: .found(lyrics), explanation: shown.isUsersChoice ? "you chose it" : song.reasons.joined(separator: ", "))
        }
        guard correction?.choice == nil || correction?.choice?.recordID == song.missingChoice else { return nil }
        return switch song.outcome {
        case .found: nil
        case .instrumental: LyricsAnswer(content: .instrumental)
        case .notSynced: LyricsAnswer(content: .notSynced, explanation: song.whyNothing)
        case .notFound: LyricsAnswer(content: .notFound, explanation: song.whyNothing)
        }
    }

    // MARK: Asking LRCLIB

    /// Finishes and saves the answer even if the caller has lost interest.
    @discardableResult
    func lookUp(_ track: Track) async throws -> SavedSong {
        if let task = running[track.id] { return try await task.value }
        let task = Task { try await self.ask(for: track) }
        running[track.id] = task
        defer { running[track.id] = nil }
        return try await task.value
    }

    private func ask(for track: Track) async throws -> SavedSong {
        let isNeeded: @Sendable () async -> Bool = { await self.playing == track.id }
        let old = song(track.id)

        // The user's choice is known, but its record is gone, for example after "Clear Saved Lyrics".
        var missingChoice: Int?
        if let choice = corrections.songs[track.id]?.choice {
            if let record = try await web.record(id: choice.recordID, isNeeded: isNeeded), Self.version(choice.source, in: record) != nil {
                var song = old ?? SavedSong(track: track, checkedAt: now(), outcome: .found)
                song.preferredRecord = record
                song.missingChoice = nil
                return keep(song)
            }
            // It may come back, so the choice is not forgotten.
            missingChoice = choice.recordID
        }

        let picker = picker(for: track)
        if picker.isInstrumentalByTitle {
            return keep(SavedSong(track: track, checkedAt: now(), outcome: .instrumental, missingChoice: missingChoice))
        }
        let exact: LyricsRecord?
        if let kept = unfinished[track.id] {
            exact = kept
        } else {
            exact = try await web.record(for: track, isNeeded: isNeeded)
            unfinished[track.id] = .some(exact)
        }
        var records = [exact].compactMap(\.self)
        if picker.needsSearch(after: exact) {
            records += try await search(for: track, with: picker, isNeeded: isNeeded)
        }
        unfinished[track.id] = nil
        if old?.outcome == .found, let record = old?.record { records.append(record) }

        var song = Self.song(track, from: picker.pick(from: Self.distinct(records)), after: old, at: now())
        song.missingChoice = missingChoice
        return keep(song)
    }

    /// Saves a new answer. Not yet if other lyrics are on the shelf right now.
    private func keep(_ new: SavedSong) -> SavedSong {
        let isOther = song(new.track.id).flatMap { shown(in: $0) }.map { $0.version != shown(in: new)?.version } ?? false
        waiting.append(new)
        if !isOther || playing != new.track.id { saveWaiting() }
        return new
    }

    /// The user may have corrected the old lyrics meanwhile. Then those stay, and count as checked.
    private func saveWaiting() {
        for var new in waiting {
            if let old = song(new.track.id) {
                if isCorrected(old), shown(in: new)?.isUsersChoice != true {
                    let answer = new
                    new = old
                    new.checkedAt = answer.checkedAt
                    new.missingChoice = answer.missingChoice
                } else if new.preferredRecord == nil {
                    new.preferredRecord = old.preferredRecord
                }
            }
            save(new)
        }
        waiting = []
    }

    private func picker(for track: Track) -> RecordPicker {
        RecordPicker(track: track, preferredLetters: corrections.artists[RecordPicker.artistKey(of: track)])
    }

    private func search(for track: Track, with picker: RecordPicker, isNeeded: @escaping @Sendable () async -> Bool) async throws -> [LyricsRecord] {
        let records = try await web.search(title: picker.searchTitle, artist: track.artist, isNeeded: isNeeded)
        latestSearch = (track.id, records)
        return records
    }

    private static func distinct(_ records: [LyricsRecord]) -> [LyricsRecord] {
        var ids: Set<Int> = []
        return records.filter { ids.insert($0.id).inserted }
    }

    private static func song(_ track: Track, from result: RecordPicker.Result, after old: SavedSong?, at date: Date) -> SavedSong {
        var song = SavedSong(track: track, checkedAt: date, outcome: .notFound)
        song.preferredRecord = old?.preferredRecord
        song.rejected = result.verdicts.compactMap { verdict in
            verdict.rejection.map { .init(recordID: verdict.recordID, reason: $0.text, kind: $0.kind) }
        }
        switch result.outcome {
        case .found(let choice):
            song.outcome = .found
            song.record = choice.record
            song.source = choice.version.source
            song.reasons = choice.reasons
            song.doubts = choice.doubts
        case _ where old?.outcome == .found:
            // Lyrics that were good enough before do not disappear.
            song = old!
            song.checkedAt = date
        case .instrumental(let record):
            song.outcome = .instrumental
            song.record = record
        case .notSynced, .notFound:
            song.outcome = result.outcome == .notSynced ? .notSynced : .notFound
            song.misses = (old?.misses ?? 0) + 1
        }
        return song
    }

    private func save(_ song: SavedSong) {
        do {
            try store.save(song)
            unsaved[song.track.id] = nil
        } catch {
            unsaved[song.track.id] = song
            onStorage(.lyricsNotSaved)
        }
    }

    // MARK: Corrections

    /// "Wrong lyrics". Switches to the next version and remembers it. Nil if there is none left.
    public func nextVersion(for trackID: String) async throws -> LyricsAnswer? {
        guard let song = song(trackID) else { return nil }
        let picker = picker(for: song.track)
        let current = shown(in: song)?.version
        var seen = corrections.songs[trackID]?.seen ?? []
        if let current { seen.insert(current.fingerprint) }

        // The other timing of the same record needs no request.
        let own = [song.preferredRecord, song.record].compactMap(\.self)
        var offer = picker.next(after: current, seen: seen, in: own.filter { $0.id == current?.recordID })
        if offer == nil {
            // Pressed again and again, one search is enough.
            let known = latestSearch.flatMap { $0.trackID == trackID ? $0.records : nil }
            let found = if let known { known } else { try await search(for: song.track, with: picker, isNeeded: { true }) }
            offer = picker.next(after: current, seen: seen, in: Self.distinct(own + found))
        }

        // Read again, because it may have changed during the search.
        var correction = corrections.songs[trackID] ?? Corrections.Song()
        correction.seen.formUnion(seen)
        guard let offer else {
            corrections.songs[trackID] = correction
            saveCorrections()
            return nil
        }
        correction.seen.insert(offer.version.fingerprint)
        correction.choice = .init(recordID: offer.record.id, source: offer.version.source, fingerprint: offer.version.fingerprint)
        corrections.songs[trackID] = correction
        if let current, current.letters != offer.version.letters {
            corrections.artists[RecordPicker.artistKey(of: song.track)] = offer.version.letters
        }
        saveCorrections()

        var changed = song
        changed.preferredRecord = offer.record
        changed.missingChoice = nil
        save(changed)
        return answer(from: changed)
    }

    /// Goes back to the app's own choice. Nil if it has to be looked up first.
    public func useOwnChoice(for trackID: String) -> LyricsAnswer? {
        let song = song(trackID)
        // The choice for the artist came from this song if its two records are in different scripts.
        if let song, let users = shown(in: song), users.isUsersChoice, let record = song.record, let source = song.source,
           let own = Self.version(source, in: record), own.version.letters != users.version.letters {
            corrections.artists[RecordPicker.artistKey(of: song.track)] = nil
        }
        change(trackID) {
            $0.choice = nil
            $0.seen = []
            $0.isHidden = false
        }
        return known(trackID)?.answer
    }

    @discardableResult
    public func hide(_ trackID: String) -> LyricsAnswer {
        change(trackID) { $0.isHidden = true }
        return LyricsAnswer(content: .hiddenByUser)
    }

    /// Remembers how far the user moved one version of a song. Another version of it keeps its own.
    public func setShift(_ seconds: Double, for version: LyricsVersion, of trackID: String) {
        change(trackID) { $0.shifts[version.fingerprint] = seconds == 0 ? nil : seconds }
    }

    private func change(_ trackID: String, _ change: (inout Corrections.Song) -> Void) {
        var song = corrections.songs[trackID] ?? Corrections.Song()
        change(&song)
        corrections.songs[trackID] = song.isEmpty ? nil : song
        saveCorrections()
    }

    private func saveCorrections() {
        do {
            try store.save(corrections)
            if savingAgain != nil { onStorage(.correctionsSaved) }
            savingAgain?.cancel()
            savingAgain = nil
        } catch {
            if savingAgain == nil { onStorage(.correctionsNotSaved) }
            savingAgain?.cancel()
            savingAgain = Task {
                try? await Task.sleep(for: pace.savesAgainAfter)
                if !Task.isCancelled { saveCorrections() }
            }
        }
    }

    // MARK: Clearing

    public var savedSongs: Int { store.songCount }
    public var correctedSongs: Int { corrections.songs.count }

    public func clear(corrections alsoCorrections: Bool) throws {
        let current = playing.flatMap { song($0) }
        try store.deleteSongs()
        unfinished = [:]
        latestSearch = nil
        waiting = []
        // The song that is playing stays on screen, so its menu has to go on working. It is not written again.
        unsaved = current.map { [$0.track.id: $0] } ?? [:]
        if alsoCorrections {
            corrections = Corrections()
            try store.save(corrections)
        }
    }
}

extension SavedSong {
    /// Such as "20 records found, none fits: 12 another length, 8 another version".
    public var whyNothing: String {
        guard !rejected.isEmpty else { return "LRCLIB has no record of it" }
        let kinds = Dictionary(grouping: rejected, by: \.kind).mapValues(\.count)
            .sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map { "\($0.value) \($0.key)" }
        return "\(rejected.count) record\(rejected.count == 1 ? "" : "s") found, none fits: \(kinds.joined(separator: ", "))"
    }
}
