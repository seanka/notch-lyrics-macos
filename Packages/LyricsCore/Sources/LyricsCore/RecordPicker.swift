import Foundation

/// Decides which LRCLIB records fit a song, and which of those is best. Finding records is easy. Many of them are
/// junk, or belong to another recording.
public struct RecordPicker: Sendable {
    /// Why a record cannot be used.
    public enum Rejection: Equatable, Sendable {
        case otherTitle, otherArtist
        /// Such as "acoustic". Empty if only the song names a version.
        case otherVersion(String)
        case noLength
        /// Seconds by which the record is longer than the song. Negative if it is shorter.
        case otherLength(Double)
        /// Between 2 and 4 seconds off, and not the closest one that fits.
        case closerOneExists(Double)
        case noTimes, noLyrics
        case tooFewLines(Int)
        /// Seconds between the end of the song and the last line.
        case goesOnAfterTheSong(Double)
        /// Right in itself, but other records say that nobody sings.
        case instrumental
    }

    /// Why the choice may be wrong, worst first.
    public enum Doubt: String, Codable, CaseIterable, Sendable {
        case timingsDiffer, lengthIsOff, maybeOtherLetters, nobodyAgrees, linesOnly, otherAlbum

        public var weight: Int {
            switch self {
            case .timingsDiffer, .lengthIsOff, .maybeOtherLetters: 4
            case .nobodyAgrees: 2
            case .linesOnly, .otherAlbum: 1
            }
        }
    }

    public struct Verdict: Equatable, Sendable {
        public var recordID: Int
        /// Nil if the record fits.
        public var rejection: Rejection?
    }

    public struct Choice: Equatable, Sendable {
        public var record: LyricsRecord
        public var version: LyricsVersion
        /// The record holds two timings that disagree.
        public var isUnsure: Bool
        /// In plain words, such as "same album".
        public var reasons: [String]
        public var doubts: [Doubt]
    }

    public enum Outcome: Equatable, Sendable {
        case found(Choice)
        /// The record that says so.
        case instrumental(LyricsRecord)
        /// The right song, but only as plain text.
        case notSynced
        case notFound
    }

    public struct Result: Equatable, Sendable {
        public var outcome: Outcome
        /// One for every record, in the order they were given.
        public var verdicts: [Verdict]
    }

    private static let closeLength = 2.0
    private static let farthestLength = 4.0
    private static let fewestLines = 5
    private static let mayGoOnFor = 2.0

    public let track: Track
    /// What the user chose for this artist before.
    public let preferredLetters: Letters?
    private let title: CleanTitle
    private let albumKey: String
    private let versionsInAlbum: Set<String>
    private let namesAreInOtherLetters: Bool

    public init(track: Track, preferredLetters: Letters? = nil) {
        self.track = track
        self.preferredLetters = preferredLetters
        title = TitleCleaner.clean(track.title)
        albumKey = Self.albumKey(track.album)
        versionsInAlbum = VersionWords.found(in: track.album)
        namesAreInOtherLetters = [track.title, track.artist, track.album].contains { Letters.shareOfOther(in: $0) > 0 }
    }

    /// The same for every way of writing the artist's name.
    public static func artistKey(of track: Track) -> String { ArtistMatch.key(track.artist[...]) }

    /// The title for a search, without endings such as "Remastered 2011".
    public var searchTitle: String { title.searchText }

    /// People file the sung words under such titles too, so the title counts for more than any record.
    public var isInstrumentalByTitle: Bool { !Set(["instrumental", "instrumentals"]).isDisjoint(with: title.versionWords) }

    private var length: Double { Double(track.durationMS) / 1000 }

    /// Which script the lyrics should be in, or nil if nothing tells. A song called "Idol" can be in Japanese.
    private var wantedLetters: Letters? { preferredLetters ?? (namesAreInOtherLetters ? .other : nil) }

    // MARK: One record

    /// A record that fits, with its timings worked out.
    struct Candidate {
        var record: LyricsRecord
        var main: LyricsVersion
        var other: LyricsVersion?
        var isUnsure: Bool
        var isFar: Bool
        var lengthDifference: Double
        var hasSameAlbum: Bool

        var hasWords: Bool { main.lyrics.timing == .words }
        var versions: [LyricsVersion] { [main] + (other.map { [$0] } ?? []) }
    }

    private enum Judgement {
        case fits(Candidate), instrumental, noTimes, rejected(Rejection)
    }

    private func judge(_ record: LyricsRecord) -> Judgement {
        if let rejection = rejectionByName(of: record) { return .rejected(rejection) }
        if let rejection = rejectionByLength(of: record) { return .rejected(rejection) }
        if record.instrumental == true { return .instrumental }

        let choice = Self.timings(in: record) { rejectionByLines(of: $0) == nil }
        guard let choice else {
            let all = Self.timings(in: record) { _ in true }
            if let all { return .rejected(rejectionByLines(of: all.main.lyrics)!) }
            return record.plainLyrics?.isEmpty == false ? .noTimes : .rejected(.noLyrics)
        }
        let difference = record.duration! - length
        return .fits(Candidate(record: record, main: choice.main, other: choice.other, isUnsure: choice.isUnsure,
                               isFar: abs(difference) >= Self.closeLength, lengthDifference: difference,
                               hasSameAlbum: Self.albumKey(record.albumName ?? "") == albumKey && !albumKey.isEmpty))
    }

    /// The record's timings that pass the test, the better one first.
    public static func timings(in record: LyricsRecord, where passes: (SyncedLyrics) -> Bool = { _ in true })
        -> (main: LyricsVersion, other: LyricsVersion?, isUnsure: Bool)? {
        func usable(_ lyrics: SyncedLyrics?) -> SyncedLyrics? {
            lyrics.flatMap { !$0.lines.isEmpty && passes($0) ? $0 : nil }
        }
        // Many records have only one of the two, and some files break the rules of their format.
        let lines = usable(record.syncedLyrics.map(LRCParser.parse))
        let document = usable(record.lyricsfile.flatMap { try? LyricsfileParser.parse($0) }?.lyrics)
        guard let choice = TimingPicker.pick(lines: lines, document: document) else { return nil }

        let first = lines.map { LyricsVersion(recordID: record.id, source: .lines, lyrics: $0) }
        let second = document.map { LyricsVersion(recordID: record.id, source: .document, lyrics: $0) }
        guard let first, let second else { return ((first ?? second)!, nil, choice.isUnsure) }
        return choice.lyrics == first.lyrics ? (first, second, choice.isUnsure) : (second, first, choice.isUnsure)
    }

    private func rejectionByName(of record: LyricsRecord) -> Rejection? {
        let other = TitleCleaner.clean(record.trackName ?? "")
        guard ArtistMatch(track.artist, record.artistName ?? "") != .none else { return .otherArtist }
        guard title.key == other.key else {
            return title.songKey == other.songKey ? .otherVersion(other.versionWords.joined(separator: " ")) : .otherTitle
        }
        if !title.guests.isEmpty, !other.guests.isEmpty, title.guests.isDisjoint(with: other.guests) {
            return .otherVersion("other guests")
        }
        // A title without a version can still be on an album that gives it away, such as a tour recording.
        if title.versionWords.isEmpty {
            let versions = VersionWords.found(in: record.albumName ?? "")
            let tooMany = versions.subtracting(versionsInAlbum)
            if !tooMany.isEmpty { return .otherVersion(tooMany.sorted().joined(separator: " ")) }
            if !versionsInAlbum.subtracting(versions).isSubset(of: VersionWords.weak) { return .otherVersion("") }
        }
        return nil
    }

    private func rejectionByLength(of record: LyricsRecord) -> Rejection? {
        guard let duration = record.duration else { return .noLength }
        let difference = duration - length
        if abs(difference) > Self.farthestLength { return .otherLength(difference) }
        if abs(difference) >= Self.closeLength, ArtistMatch(track.artist, record.artistName ?? "") != .exact {
            return .otherLength(difference)
        }
        return nil
    }

    private func rejectionByLines(of lyrics: SyncedLyrics) -> Rejection? {
        if lyrics.lines.count < Self.fewestLines { return .tooFewLines(lyrics.lines.count) }
        let late = lyrics.lines.last!.start - length
        return late > Self.mayGoOnFor ? .goesOnAfterTheSong(late) : nil
    }

    nonisolated(unsafe) private static let kindOfAlbum = /\s+-\s+(?:EP|Single)\s*$/.ignoresCase()

    private static func albumKey(_ album: String) -> String {
        NameKey.of(album.replacing(kindOfAlbum, with: ""))
    }

    // MARK: Several records

    /// Whether the answer to the exact question is good enough, or a search might find something better.
    public func needsSearch(after exact: LyricsRecord?) -> Bool {
        guard let exact else { return true }
        switch judge(exact) {
        case .instrumental: return false
        case .noTimes, .rejected: return true
        case .fits(let candidate):
            if candidate.isFar || !candidate.hasWords || namesAreInOtherLetters { return true }
            return preferredLetters != nil && candidate.main.letters != preferredLetters
        }
    }

    public func pick(from records: [LyricsRecord]) -> Result {
        let judged = judgeAll(records)
        var verdicts = judged.verdicts

        let ranked = rank(judged.candidates)
        // Records of sung versions get filed under an instrumental, copied with many different lengths. So what counts
        // is how many different timings there are, not how many records.
        let instrumentals = records.filter { $0.instrumental == true && rejectionByName(of: $0) == nil }
        let timings = Set(judged.candidates.map(\.main.fingerprint)).count
        if !instrumentals.isEmpty, instrumentals.count >= timings, ranked.first?.candidate.hasWords != true {
            for index in verdicts.indices where verdicts[index].rejection == nil && records[index].instrumental != true {
                verdicts[index].rejection = .instrumental
            }
            return Result(outcome: .instrumental(instrumentals[0]), verdicts: verdicts)
        }
        guard let best = ranked.first else {
            return Result(outcome: judged.hasPlainText ? .notSynced : .notFound, verdicts: verdicts)
        }
        return Result(outcome: .found(choice(best, among: judged.candidates)), verdicts: verdicts)
    }

    private func judgeAll(_ records: [LyricsRecord]) -> (candidates: [Candidate], verdicts: [Verdict], hasPlainText: Bool) {
        var candidates: [Candidate] = []
        var verdicts: [Verdict] = []
        var hasPlainText = false
        for record in records {
            var rejection: Rejection?
            switch judge(record) {
            case .fits(let candidate): candidates.append(candidate)
            case .instrumental: break
            case .noTimes: (hasPlainText, rejection) = (true, .noTimes)
            case .rejected(let reason): rejection = reason
            }
            verdicts.append(Verdict(recordID: record.id, rejection: rejection))
        }

        // A record 2 to 4 seconds off is only good enough if there is nothing closer.
        if let closest = candidates.map({ abs($0.lengthDifference) }).min() {
            let limit = closest < Self.closeLength ? Self.closeLength : closest + 0.5
            for candidate in candidates where candidate.isFar && abs(candidate.lengthDifference) >= limit {
                for index in verdicts.indices where verdicts[index].recordID == candidate.record.id {
                    verdicts[index].rejection = .closerOneExists(candidate.lengthDifference)
                }
            }
            candidates.removeAll { $0.isFar && abs($0.lengthDifference) >= limit }
        }
        return (candidates, verdicts, hasPlainText)
    }

    private struct Ranked {
        var candidate: Candidate
        var hasRightLetters: Bool
        /// How many other, different timings say the same.
        var agreeing: Int
    }

    /// Best first. The order in which the server sent them never counts, and neither does a closer length.
    private func rank(_ candidates: [Candidate]) -> [Ranked] {
        let highestShare = candidates.map(\.main.profile.shareOfOtherLetters).max() ?? 0
        let ranked = candidates.map { candidate in
            // Some records alternate the original with Latin letters. The pure original is better.
            let hasRightLetters = switch wantedLetters {
            case .latin: candidate.main.letters == .latin
            case .other: candidate.main.profile.shareOfOtherLetters >= 0.75 * highestShare
            case nil: true
            }
            return Ranked(candidate: candidate, hasRightLetters: hasRightLetters, agreeing: agreeing(with: candidate, among: candidates))
        }
        func order(_ item: Ranked) -> (Int, Int, Int, Int, Int) {
            (item.hasRightLetters ? 0 : 1, item.candidate.hasWords ? 0 : 1, item.candidate.hasSameAlbum ? 0 : 1,
             -item.agreeing, item.candidate.record.id)
        }
        return ranked.sorted { order($0) < order($1) }
    }

    /// Copies of the same file count once.
    private func agreeing(with candidate: Candidate, among candidates: [Candidate]) -> Int {
        var others: [String: LyricsVersion] = [:]
        for other in candidates where other.record.id != candidate.record.id {
            for version in other.versions { others[version.fingerprint] = version }
        }
        others[candidate.main.fingerprint] = nil
        return others.values.count { $0.profile.looksLike(candidate.main.profile) }
    }

    private func choice(_ best: Ranked, among candidates: [Candidate]) -> Choice {
        let chosen = best.candidate
        let bothLetters = Set(candidates.map(\.main.letters)).count > 1

        var reasons = ["same title, artist and version"]
        if chosen.hasSameAlbum { reasons.append("same album") }
        reasons.append("length \(String(format: "%.1f", abs(chosen.lengthDifference))) s off")
        if bothLetters, wantedLetters != nil, best.hasRightLetters {
            reasons.append(wantedLetters == .latin ? "in Latin letters, as you chose" : "in the original script")
        }
        reasons.append(chosen.hasWords ? "a time for every word" : "a time for every line")
        if best.agreeing > 0 { reasons.append("\(best.agreeing) other timing\(best.agreeing == 1 ? "" : "s") agree\(best.agreeing == 1 ? "s" : "")") }

        var doubts: [Doubt] = []
        if chosen.isUnsure { doubts.append(.timingsDiffer) }
        if chosen.isFar { doubts.append(.lengthIsOff) }
        if bothLetters, wantedLetters == nil { doubts.append(.maybeOtherLetters) }
        // Without a search there is nothing to compare with.
        if candidates.count > 1, best.agreeing == 0 { doubts.append(.nobodyAgrees) }
        if !chosen.hasWords { doubts.append(.linesOnly) }
        if !chosen.hasSameAlbum { doubts.append(.otherAlbum) }
        return Choice(record: chosen.record, version: chosen.main, isUnsure: chosen.isUnsure, reasons: reasons, doubts: doubts)
    }

    // MARK: "Wrong lyrics"

    /// What to offer when the user says the lyrics are wrong. First the other timing of the same record, then other
    /// records, starting with those in another script. Nothing that looks like a version seen before.
    public func next(after current: LyricsVersion?, seen: Set<String>, in records: [LyricsRecord]) -> (record: LyricsRecord, version: LyricsVersion)? {
        let ranked = rank(judgeAll(records).candidates).map(\.candidate)
        var ordered: [(record: LyricsRecord, version: LyricsVersion)] = []
        if let same = records.first(where: { $0.id == current?.recordID }) {
            let timings = Self.timings(in: same) { rejectionByLines(of: $0) == nil }
            for version in [timings?.main, timings?.other].compactMap(\.self) { ordered.append((same, version)) }
        }
        let mains = ranked.map { (record: $0.record, version: $0.main) }
        ordered += mains.filter { $0.version.letters != current?.letters } + mains.filter { $0.version.letters == current?.letters }
        ordered += ranked.compactMap { candidate in candidate.other.map { (candidate.record, $0) } }

        let known = ordered.map(\.version).filter { seen.contains($0.fingerprint) } + (current.map { [$0] } ?? [])
        return ordered.first { offer in
            !seen.contains(offer.version.fingerprint) && !known.contains { $0.profile.looksLike(offer.version.profile) }
        }
    }
}

extension RecordPicker.Rejection {
    public var text: String {
        func seconds(_ value: Double) -> String { String(format: "%.1f s", abs(value)) }
        return switch self {
        case .otherTitle: "another title"
        case .otherArtist: "another artist"
        case .otherVersion(""): "not this version"
        case .otherVersion(let words): "another version (\(words))"
        case .noLength: "its length is not given"
        case .otherLength(let by): "\(seconds(by)) \(by > 0 ? "longer" : "shorter") than the song"
        case .closerOneExists(let by): "\(seconds(by)) \(by > 0 ? "longer" : "shorter"), and a closer one fits"
        case .noTimes: "only text without times"
        case .noLyrics: "no lyrics in it"
        case .tooFewLines(let count): "only \(count) line\(count == 1 ? "" : "s")"
        case .goesOnAfterTheSong(let by): "goes on for \(seconds(by)) after the song ends"
        case .instrumental: "other records say this is an instrumental"
        }
    }
}

extension RecordPicker.Rejection {
    /// Without the details, for counting.
    public var kind: String {
        switch self {
        case .otherVersion: "another version"
        case .otherLength, .closerOneExists: "another length"
        case .tooFewLines: "too few lines"
        case .goesOnAfterTheSong: "longer than the song"
        case .otherTitle, .otherArtist, .noLength, .noTimes, .noLyrics, .instrumental: text
        }
    }
}

extension RecordPicker.Doubt {
    public var text: String {
        switch self {
        case .timingsDiffer: "its two timings differ"
        case .lengthIsOff: "2 to 4 s off in length"
        case .maybeOtherLetters: "also exists in another script"
        case .nobodyAgrees: "no other timing agrees"
        case .linesOnly: "no word times"
        case .otherAlbum: "from another album"
        }
    }
}
