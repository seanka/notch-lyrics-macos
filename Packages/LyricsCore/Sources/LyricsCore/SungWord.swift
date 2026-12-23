/// A word of a phrase, and when it is sung.
public struct SungWord: Equatable, Sendable {
    /// Where it is in the text of the phrase, without spaces around it. In UTF-16 units, because text drawing counts in them.
    public var place: Range<Int>
    public var start: Double
    /// Never before `start`, and never after the next word starts.
    public var end: Double

    public init(place: Range<Int>, start: Double, end: Double) {
        self.place = place
        self.start = start
        self.end = end
    }
}

extension LyricLine {
    /// A word without an end counts as sung after this many seconds per letter, or when the next word starts.
    private static let slowestSinging = 0.15
    private static let shortestGuess = 0.25

    /// The words with their places in `text`. Empty if the line has none, or if they do not add up to its text:
    /// then nobody can say which time belongs to which word. One time for a line of several words is no word timing either.
    func sungWords() -> [SungWord] {
        guard !words.isEmpty, words.count > 1 || !text.contains(" ") else { return [] }
        /// The places of all letters. Spaces are left out, because the words in a file may have more or fewer of them.
        var letters: [(scalar: Unicode.Scalar, place: Range<Int>)] = []
        var place = 0
        for scalar in text.unicodeScalars {
            let length = UTF16.width(scalar)
            if !scalar.properties.isWhitespace { letters.append((scalar, place..<place + length)) }
            place += length
        }

        var result: [SungWord] = []
        /// Letters of each word in `result`.
        var lengths: [Int] = []
        var used = 0
        for word in words {
            let scalars = word.text.unicodeScalars.filter { !$0.properties.isWhitespace }
            guard !scalars.isEmpty else { continue }
            guard used + scalars.count <= letters.count, zip(scalars, letters[used...]).allSatisfy({ $0 == $1.scalar }) else { return [] }
            // Files contain mistakes. Time must not run backwards.
            let start = max(Double(word.startMS) / 1000, result.last?.start ?? self.start)
            let end = word.endMS.map { Double($0) / 1000 } ?? start + max(Double(scalars.count) * Self.slowestSinging, Self.shortestGuess)
            result.append(SungWord(place: letters[used].place.lowerBound..<letters[used + scalars.count - 1].place.upperBound,
                                   start: start, end: max(end, start)))
            lengths.append(scalars.count)
            used += scalars.count
        }
        guard used == letters.count else { return [] }
        for index in result.indices.dropLast() { result[index].end = min(result[index].end, result[index + 1].start) }
        return result
    }
}

extension [SungWord] {
    /// The words within one part of the text, with places counted from its beginning. A word that was cut in two, which
    /// happens in scripts without spaces, is sung in both parts, one after the other.
    func part(_ part: Range<Int>) -> [SungWord] {
        compactMap { word in
            let place = word.place.clamped(to: part)
            guard !place.isEmpty else { return nil }
            func time(_ position: Int) -> Double {
                if position == word.place.upperBound { return word.end }
                return word.start + (word.end - word.start) * Double(position - word.place.lowerBound) / Double(word.place.count)
            }
            return SungWord(place: place.lowerBound - part.lowerBound..<place.upperBound - part.lowerBound,
                            start: time(place.lowerBound), end: time(place.upperBound))
        }
    }
}
