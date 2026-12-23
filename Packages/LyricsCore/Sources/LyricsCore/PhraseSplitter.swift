import Foundation

/// Part of a line, or a whole line if it fits.
public struct Phrase: Equatable, Sendable {
    public var text: String
    public var start: Double
    /// 1 for normal text. Smaller only for a line that is too long to fit and too fast to split.
    public var scale: Double
    /// Empty unless the file has a time for every word.
    public var words: [SungWord]

    public init(text: String, start: Double, scale: Double = 1, words: [SungWord] = []) {
        self.text = text
        self.start = start
        self.scale = scale
        self.words = words
    }
}

/// Splits lines that are too wide for the shelf into phrases that are shown one after the other.
public struct PhraseSplitter {
    public var maxWidth: Double
    /// Text never gets smaller than this part of its normal size, unless a line is over so fast that nothing else fits.
    public var smallestScale: Double
    /// Seconds each phrase stays, so that it can be read.
    public var shortest = 0.9
    /// The width of a text at normal size. Passed in, because measuring needs a typeface.
    public var measure: (String) -> Double

    /// Singing rarely takes longer than this per character. Used when only the start of a line is known.
    private static let slowestSinging = 0.15
    private static let scales = [1, 0.9, 0.8, 0.7, 0.6]
    /// How long phrases stay if even the smallest text is not enough.
    private static let hurried = [0.8, 0.7, 0.6, 0.5]
    private static let mostPhrases = 8

    public init(maxWidth: Double, smallestScale: Double = 0.6, measure: @escaping (String) -> Double) {
        self.maxWidth = maxWidth
        self.smallestScale = smallestScale
        self.measure = measure
    }

    /// `until` is when the line leaves the screen, or infinity if nothing follows it.
    public func split(_ line: LyricLine, until: Double) -> [Phrase] {
        let width = measure(line.text)
        let words = line.sungWords()
        guard width > maxWidth else { return [Phrase(text: line.text, start: line.start, words: words)] }

        let whole = Phrase(text: line.text, start: line.start, scale: maxWidth / width, words: words)
        // Not even the smallest text would do, and trying it for a very long line takes seconds.
        guard width <= Double(Self.mostPhrases) * maxWidth / smallestScale else { return [whole] }

        let places = places(in: line, until: until)
        let sizes = Self.scales.filter { $0 > smallestScale } + [smallestScale]
        // Smaller text first, and faster phrases only when that is not enough.
        let ways = sizes.map { ($0, shortest) } + Self.hurried.map { (smallestScale, $0) }
        for (scale, stay) in ways {
            // Adding up the parts is slightly off because of kerning, so leave a little room.
            let limit = maxWidth / scale - 2
            for count in (scale == 1 ? 2 : 1)...Self.mostPhrases {
                guard let cuts = cuts(places, into: count, limit: limit, stay: stay, until: until) else { continue }
                return zip(cuts, cuts.dropFirst()).map { from, to in
                    let text = line.text[places[from].index..<places[to].index]
                    let trimmed = text.trimmingCharacters(in: .whitespaces)
                    // Cuts come right before a letter, so only the end was trimmed.
                    let first = places[from].index.utf16Offset(in: line.text)
                    return Phrase(text: trimmed, start: places[from].time, scale: scale, words: words.part(first..<first + trimmed.utf16.count))
                }
            }
        }
        return [whole]
    }

    // MARK: Where a line may be cut

    private struct Place {
        var index: String.Index
        /// Width of the text before it.
        var width: Double
        /// When the text after it is sung.
        var time: Double
        var followsPunctuation: Bool
    }

    /// The beginning of the line, every place where it may be cut, and its end.
    private func places(in line: LyricLine, until: Double) -> [Place] {
        let text = line.text
        let clock = SingingClock(line: line, until: until, slowest: Self.slowestSinging)
        return ([text.startIndex] + Self.cuts(in: text) + [text.endIndex]).map { index in
            let before = text[..<index]
            return Place(
                index: index,
                width: before.isEmpty ? 0 : measure(String(before)),
                time: clock.time(after: before.count { !$0.isWhitespace }),
                followsPunctuation: before.last { !$0.isWhitespace }.map { $0.isPunctuation && !"'’-".contains($0) } ?? false
            )
        }
    }

    /// After every space, and between words in scripts that are written without spaces.
    private static func cuts(in text: String) -> [String.Index] {
        var cuts: Set<String.Index> = []
        for index in text.indices.dropFirst() where text[text.index(before: index)].isWhitespace && !text[index].isWhitespace {
            cuts.insert(index)
        }
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, range, _, _ in
            guard range.lowerBound > text.startIndex, text[range.lowerBound].isWrittenWithoutSpaces else { return }
            // An opening bracket or quote belongs to the word after it.
            var index = range.lowerBound
            while index > text.startIndex, "「『（(【〈《“‘".contains(text[text.index(before: index)]) {
                index = text.index(before: index)
            }
            if index > text.startIndex { cuts.insert(index) }
        }
        return cuts.sorted()
    }

    // MARK: Choosing the cuts

    /// The best way to cut the line into `count` phrases, as positions in `places`. Nil if there is none in which
    /// every phrase fits and stays long enough. Prefers phrases of similar width, and cuts after punctuation.
    private func cuts(_ places: [Place], into count: Int, limit: Double, stay: Double, until: Double) -> [Int]? {
        let last = places.count - 1
        guard count <= last else { return nil }
        let ideal = places[last].width / Double(count)

        /// For every place, the cheapest way to get there with the phrases so far.
        var best: [Int: (cost: Double, path: [Int])] = [0: (0, [0])]
        for phrase in 1...count {
            var next: [Int: (cost: Double, path: [Int])] = [:]
            for (from, way) in best {
                for to in (from + 1)..<max(from + 1, last + 1) where (to == last) == (phrase == count) {
                    let width = places[to].width - places[from].width
                    guard width <= limit else { break }
                    let leaves = to == last ? until : places[to].time
                    guard leaves - places[from].time >= stay else { continue }
                    let unevenness = (width - ideal) / maxWidth
                    let cost = way.cost + unevenness * unevenness + (to == last || places[to].followsPunctuation ? 0 : 0.05)
                    if cost < next[to]?.cost ?? .infinity { next[to] = (cost, way.path + [to]) }
                }
            }
            best = next
        }
        return best[last]?.path
    }
}

/// Tells when each part of a line is sung: from word times if there are any, otherwise in proportion to its length.
private struct SingingClock {
    /// Characters sung so far, not counting spaces, and the time at which that happens.
    private var marks: [(count: Int, time: Double)] = []

    init(line: LyricLine, until: Double, slowest: Double) {
        let total = line.text.count { !$0.isWhitespace }
        var count = 0
        for word in line.words {
            let length = word.text.count { !$0.isWhitespace }
            let start = Double(word.startMS) / 1000
            // Files contain mistakes. Time must not run backwards.
            marks.append((count, max(start, marks.last?.time ?? line.start)))
            count += length
        }
        if count == total, let last = line.words.last {
            marks.append((total, max(Double(last.endMS ?? last.startMS) / 1000, marks.last?.time ?? line.start)))
        } else {
            let end = min(line.end ?? line.start + Double(total) * slowest, until)
            marks = [(0, line.start), (max(total, 1), max(end, line.start))]
        }
    }

    func time(after count: Int) -> Double {
        guard let next = marks.firstIndex(where: { $0.count >= count }) else { return marks[marks.count - 1].time }
        guard marks[next].count > count, next > 0 else { return marks[next].time }
        let (from, to) = (marks[next - 1], marks[next])
        return from.time + (to.time - from.time) * Double(count - from.count) / Double(to.count - from.count)
    }
}

private extension Character {
    var isWrittenWithoutSpaces: Bool {
        guard let scalar = unicodeScalars.first else { return false }
        return switch scalar.value {
        case 0x3040...0x30FF, 0x31F0...0x31FF: true  // Japanese
        case 0x0E00...0x0EFF, 0x1000...0x109F, 0x1780...0x17FF: true  // Thai, Lao, Burmese, Khmer
        default: scalar.properties.isIdeographic
        }
    }
}
