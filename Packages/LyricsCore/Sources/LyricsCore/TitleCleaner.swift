import Foundation

/// A title, taken apart into the song and the version of it.
public struct CleanTitle: Equatable, Sendable {
    /// Without endings that say nothing about the version. Fit for a search.
    public var searchText: String
    /// Equal for two titles that mean the same song in the same version.
    var key: String
    /// Equal for two titles that mean the same song, in whatever version.
    var songKey: String
    /// Words such as "acoustic" or "english", in the order of the title.
    var versionWords: [String]
    /// Guests named in the title, as in "(feat. …)".
    var guests: Set<String>
}

/// Text in brackets or after a dash usually names a version, and versions have to match. Only a few endings are
/// known to change nothing: a remaster, a guest, the film a song is from, and "Single Version".
public enum TitleCleaner {
    nonisolated(unsafe) private static let dash = /(?:^|\s+)[-‐‑‒–—―]\s+/
    nonisolated(unsafe) private static let guestsAtEnd = /\s(?:feat\.?|ft\.|featuring)\s+(.+)$/.ignoresCase()
    nonisolated(unsafe) private static let guestsAtStart = /^\s*(?:feat\.?|ft\.?|featuring)\s*/.ignoresCase()

    public static func clean(_ title: String) -> CleanTitle {
        var kept: [String] = []
        var versionWords: [String] = []
        var songWords: [String] = []
        var guests: Set<String> = []

        for (index, part) in parts(of: title).enumerated() {
            if index == 0 {
                let song = splitGuests(part)
                guests.formUnion(song.guests)
                kept.append(song.text)
                songWords = NameKey.words(in: song.text)
                continue
            }
            switch meaning(of: part) {
            case .guests(let names): guests.formUnion(names)
            case .harmless: break
            case .version(let words):
                kept.append(part)
                versionWords += words
            }
        }

        let searchText = kept.joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let words = songWords + versionWords
        return CleanTitle(
            searchText: searchText.isEmpty ? title : searchText,
            key: words.isEmpty ? NameKey.of(title) : words.joined(),
            songKey: songWords.isEmpty ? NameKey.of(title) : songWords.joined(),
            versionWords: versionWords,
            guests: guests
        )
    }

    private enum Meaning {
        case guests(Set<String>), harmless, version([String])
    }

    /// The song first, then every note in brackets or after a dash. "(Sittin' On) The Dock" starts with a note
    /// that belongs to the song, so whatever comes before the song's own words is kept with them.
    private static func parts(of title: String) -> [String] {
        var pieces: [(text: String, isNote: Bool)] = [("", false)]
        var depth = 0
        for character in title {
            if "([{（［【".contains(character) {
                if depth == 0 { pieces.append(("", true)) } else { pieces[pieces.count - 1].text.append(character) }
                depth += 1
            } else if ")]}）］】".contains(character), depth > 0 {
                depth -= 1
                if depth == 0 { pieces.append(("", false)) } else { pieces[pieces.count - 1].text.append(character) }
            } else {
                pieces[pieces.count - 1].text.append(character)
            }
        }

        var song = ""
        var notes: [String] = []
        var afterDash = false
        for piece in pieces {
            if piece.isNote {
                if song.allSatisfy(\.isWhitespace), !afterDash { song += piece.text } else { notes.append(piece.text) }
                continue
            }
            let runs = piece.text.split(separator: dash, omittingEmptySubsequences: false)
            for (index, run) in runs.enumerated() {
                if index > 0, !song.allSatisfy(\.isWhitespace) { afterDash = true }
                guard !run.allSatisfy(\.isWhitespace) else { continue }
                if afterDash { notes.append(String(run)) } else { song += (song.isEmpty ? "" : " ") + run }
            }
        }
        return [song] + notes
    }

    private static func splitGuests(_ text: String) -> (text: String, guests: Set<String>) {
        guard let match = text.firstMatch(of: guestsAtEnd) else { return (text, []) }
        return (String(text[..<match.range.lowerBound]), ArtistMatch.names(in: String(match.1)))
    }

    private static func meaning(of note: String) -> Meaning {
        let words = NameKey.words(in: note)
        guard let first = words.first else { return .harmless }
        if VersionWords.all.isDisjoint(with: words) {
            if ["feat", "ft", "featuring"].contains(first) {
                let names = note.replacing(guestsAtStart, with: "", maxReplacements: 1)
                return .guests(ArtistMatch.names(in: names))
            }
            if first == "from", words.count > 1 { return .harmless }
        }
        let known: Set = ["remaster", "remastered", "single"]
        let filler: Set = ["version", "digital", "digitally", "stereo", "mono", "in", "the", "anniversary", "edition"]
        if !known.isDisjoint(with: words), words.allSatisfy({ known.contains($0) || filler.contains($0) || isNumber($0) }) {
            return .harmless
        }
        let telling = words.filter { !["version", "ver"].contains($0) }
        return .version(telling.isEmpty ? words : telling)
    }

    /// Such as "2011" or "50th".
    private static func isNumber(_ word: String) -> Bool {
        word.first!.isNumber && word.drop(while: \.isNumber).count <= 2
    }
}

/// Words that say a recording is not the usual one.
enum VersionWords {
    static let all: Set = ["live", "vivo", "directo", "concert", "konser", "tour", "unplugged", "acoustic", "acustico", "akustik",
                           "karaoke", "instrumental", "instrumentals", "demo", "demos", "session", "sessions", "remix", "remixes", "remixed"]

    /// An album of remixes often starts with the original song, so this says little about a song in it.
    static let weak: Set = ["remix", "remixes", "remixed"]

    static func found(in text: String) -> Set<String> {
        all.intersection(NameKey.words(in: text))
    }
}
