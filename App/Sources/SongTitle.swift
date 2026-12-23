import AppKit
import LyricsCore

/// The title and the artist of a song in one small line, as "Title · Artist".
nonisolated struct SongTitle: Equatable {
    /// Without a guest or a remaster in it. One of the two may be empty, if Spotify does not know it.
    let title: String
    let artist: String

    /// Nil if there is nothing to show.
    init?(_ track: Track) {
        title = TitleCleaner.shown(track.title)
        artist = TitleCleaner.oneLine(track.artist)
        if title.isEmpty, artist.isEmpty { return nil }
    }

    /// If both are long, the artist gets at least this part of the line.
    private static let leastForArtist = 0.4

    /// Of the whole line.
    func width(size: CGFloat) -> CGFloat { Self.width(line(title, artist, size: size, increasesContrast: false)) }

    /// The line, with an ellipsis where something is too long.
    func fitted(to room: CGFloat, size: CGFloat, increasesContrast: Bool) -> NSAttributedString {
        func whole(_ title: String, _ artist: String) -> NSAttributedString { line(title, artist, size: size, increasesContrast: increasesContrast) }
        func fits(_ title: String, _ artist: String, _ room: CGFloat) -> Bool { Self.width(whole(title, artist)) <= room }

        if fits(title, artist, room) { return whole(title, artist) }
        if title.isEmpty { return whole("", Self.cut(artist) { fits("", $0, room) }) }
        if artist.isEmpty { return whole(Self.cut(title) { fits($0, "", room) }, "") }
        // A short title leaves the artist all the room it does not need, and the other way round.
        let forArtist = max(room * Self.leastForArtist, room - Self.width(whole(title, "")) - Self.width(separator(size, increasesContrast)))
        let artist = Self.cut(artist) { fits("", $0, forArtist) }
        return whole(Self.cut(title) { fits($0, artist, room) }, artist)
    }

    /// The longest beginning that fits. Cut between characters as a reader sees them, so an accent, a Thai vowel or an
    /// emoji is never torn apart.
    private static func cut(_ text: String, _ fits: (String) -> Bool) -> String {
        if fits(text) { return text }
        let characters = Array(text)
        func beginning(_ count: Int) -> String {
            String(characters[..<count]).trimmingCharacters(in: .whitespaces) + "…"
        }
        var (low, high) = (0, characters.count)
        while high - low > 1 {
            let middle = (low + high) / 2
            if fits(beginning(middle)) { low = middle } else { high = middle }
        }
        return beginning(low)
    }

    // MARK: Drawing

    private func line(_ title: String, _ artist: String, size: CGFloat, increasesContrast: Bool) -> NSAttributedString {
        let line = NSMutableAttributedString()
        if !title.isEmpty {
            line.append(Self.part(title, size, .semibold, increasesContrast ? IslandLayout.titleWhiteInContrast : IslandLayout.titleWhite))
        }
        if !title.isEmpty, !artist.isEmpty { line.append(separator(size, increasesContrast)) }
        if !artist.isEmpty {
            line.append(Self.part(artist, size, .medium, increasesContrast ? IslandLayout.artistWhiteInContrast : IslandLayout.artistWhite))
        }
        return line
    }

    private func separator(_ size: CGFloat, _ increasesContrast: Bool) -> NSAttributedString {
        Self.styled("  ·  ", size, .medium, increasesContrast ? IslandLayout.artistWhiteInContrast : IslandLayout.artistWhite)
    }

    /// Between two marks that keep its direction of writing to itself. Without them, a Hebrew title and an Arabic
    /// artist would change places, and a bracket at the end could jump to the other side.
    private static func part(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight, _ white: CGFloat) -> NSAttributedString {
        styled("\u{2068}\(text)\u{2069}", size, weight, white)
    }

    private static func styled(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight, _ white: CGFloat) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                      .foregroundColor: NSColor(white: 1, alpha: white)])
    }

    private static func width(_ line: NSAttributedString) -> CGFloat {
        CTLineGetTypographicBounds(CTLineCreateWithAttributedString(line), nil, nil, nil)
    }
}
