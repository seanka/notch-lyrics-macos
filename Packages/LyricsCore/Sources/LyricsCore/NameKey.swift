import Foundation

/// Reduces a title or a name to what a person would call the same: no case, accents, punctuation or spaces.
enum NameKey {
    static func of(_ text: String) -> String {
        let key = words(in: text).joined()
        // Some titles are nothing but punctuation.
        return key.isEmpty ? text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() : key
    }

    static func words(in text: String) -> [String] {
        // Full-width letters and half-width kana become the ordinary ones.
        text.precomposedStringWithCompatibilityMapping
            .filter { !"'’‘`´ʼ".contains($0) }
            .map(folded).joined()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    private static func folded(_ character: Character) -> String {
        switch character {
        case "&", "+": " and "
        // Without its accent, "ga" would become "ka".
        case "\u{3040}"..."\u{30FF}": String(character)
        default: String(character).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
    }
}

/// Which letters a text is written in. Enough to tell an original from its version in Latin letters.
public enum Letters: String, Codable, Sendable {
    case latin
    /// Japanese, Korean, Chinese and every other script.
    case other

    public init(of text: String) {
        self = Self.shareOfOther(in: text) < 0.1 ? .latin : .other
    }

    /// From 0 to 1.
    static func shareOfOther(in text: String) -> Double {
        var (latin, other) = (0, 0)
        for character in text where character.isLetter {
            switch character.unicodeScalars.first!.value {
            case ..<0x250, 0x1E00..<0x1F00, 0xFF21...0xFF5A: latin += 1
            default: other += 1
            }
        }
        return latin + other == 0 ? 0 : Double(other) / Double(latin + other)
    }
}

/// Compares the artist Spotify names with the one in a record, which may list guests as well.
enum ArtistMatch {
    case exact, oneOfSeveral, none

    // Patterns are kept, here and in the other files, because Swift translates one again each time it is written in
    // running code. Nothing changes them after that, so sharing them is safe.
    nonisolated(unsafe) private static let separators =
        /\s*[,&+\/;•·|×、，()（）]\s*|\s+(?:x|and|with|vs\.?|feat\.?|ft\.?|featuring)\s+/.ignoresCase()

    init(_ a: String, _ b: String) {
        let (first, second) = (Self.key(a[...]), Self.key(b[...]))
        if first == second {
            self = .exact
        } else if Self.names(in: b).contains(first) || Self.names(in: a).contains(second) {
            self = .oneOfSeveral
        } else {
            self = .none
        }
    }

    /// Every name the text may contain. "A & B, C" can mean A, B and C, but also the duo "A & B" and C.
    static func names(in text: String) -> Set<String> {
        var parts: [Range<String.Index>] = []
        var start = text.startIndex
        for separator in text.ranges(of: separators) {
            parts.append(start..<separator.lowerBound)
            start = separator.upperBound
        }
        parts.append(start..<text.endIndex)
        parts.removeAll { $0.isEmpty }
        var names: Set<String> = []
        for first in parts.indices {
            for last in parts.indices[first...] {
                names.insert(key(text[parts[first].lowerBound..<parts[last].upperBound]))
            }
        }
        return names
    }

    static func key(_ name: Substring) -> String {
        let words = NameKey.words(in: String(name))
        guard words.count > 1, words[0] == "the" else { return NameKey.of(String(name)) }
        return words.dropFirst().joined()
    }
}
