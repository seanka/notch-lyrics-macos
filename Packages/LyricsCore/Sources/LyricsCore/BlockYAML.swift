/// The small part of YAML that Lyricsfile documents use: indented mappings and lists, and text.
///
/// Every value stays text. A general YAML library would turn an unquoted "yes" or "no" in a lyric
/// into true or false. Anything outside this subset is an error, never a guess.
indirect enum BlockYAML: Equatable {
    case text(String)
    case mapping([String: BlockYAML])
    case list([BlockYAML])

    static func parse(_ source: String) throws(LyricsfileError) -> BlockYAML {
        var reader = Reader(source)
        return try reader.document()
    }
}

private struct Reader {
    /// Real documents have three levels. Without a limit, a document made to do harm could crash the app.
    private static let mostLevels = 50

    private var lines: [Substring]
    private var next = 0
    private var level = 0

    init(_ source: String) {
        let body = source.first == "\u{FEFF}" ? source.dropFirst() : source[...]
        lines = body.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    }

    mutating func document() throws(LyricsfileError) -> BlockYAML {
        skipBlankLines()
        if next < lines.count, lines[next] == "---" { next += 1 }
        let root = try mapping(indent: 0)
        skipBlankLines()
        guard next == lines.count || lines[next] == "..." else { throw unrecognised() }
        return root
    }

    // MARK: Structure

    private mutating func mapping(indent: Int) throws(LyricsfileError) -> BlockYAML {
        var entries: [String: BlockYAML] = [:]
        while let line = peek(), Self.indent(of: line) == indent {
            guard let (key, value) = Self.keyAndValue(line.dropFirst(indent)) else { throw unrecognised() }
            guard entries[key] == nil else { throw unrecognised() }
            next += 1
            entries[key] = try self.value(value, keyIndent: indent)
        }
        return .mapping(entries)
    }

    private mutating func list(indent: Int) throws(LyricsfileError) -> BlockYAML {
        var items: [BlockYAML] = []
        while let line = peek(), Self.indent(of: line) == indent, line.dropFirst(indent).hasPrefix("- ") {
            // "- text: x" opens a mapping whose keys line up with "text".
            let inner = line.dropFirst(indent + 2)
            let keyIndent = indent + 2 + Self.indent(of: inner)
            guard Self.keyAndValue(inner.drop { $0 == " " }) != nil else { throw unrecognised() }
            lines[next] = Substring(String(repeating: " ", count: keyIndent) + inner.drop { $0 == " " })
            items.append(try mapping(indent: keyIndent))
        }
        return .list(items)
    }

    private mutating func value(_ start: Substring, keyIndent: Int) throws(LyricsfileError) -> BlockYAML {
        let start = Self.trimmed(start)
        switch start.first {
        case nil:
            return try nested(keyIndent: keyIndent)
        case "'":
            return .text(try quoted(start.dropFirst(), quote: "'"))
        case "\"":
            return .text(try quoted(start.dropFirst(), quote: "\""))
        case "|", ">":
            return .text(try blockText(header: start, keyIndent: keyIndent))
        case "[" where start == "[]":
            return .list([])
        case "{" where start == "{}":
            return .mapping([:])
        case "[", "{", "&", "*", "!", "%", "@", "`":
            throw unrecognised(at: next - 1)
        default:
            return .text(plain(start, keyIndent: keyIndent))
        }
    }

    /// The value of a key with nothing after the colon: a list, a mapping, or empty text.
    private mutating func nested(keyIndent: Int) throws(LyricsfileError) -> BlockYAML {
        guard let line = peek() else { return .text("") }
        guard level < Self.mostLevels else { throw unrecognised() }
        level += 1
        defer { level -= 1 }
        let indent = Self.indent(of: line)
        // YAML lets a list sit at the same indent as its key.
        if indent >= keyIndent, line.dropFirst(indent).hasPrefix("- ") { return try list(indent: indent) }
        if indent > keyIndent { return try mapping(indent: indent) }
        return .text("")
    }

    // MARK: Text

    private mutating func plain(_ start: Substring, keyIndent: Int) -> String {
        var folder = LineFolder(first: Self.withoutComment(start))
        while next < lines.count {
            let line = lines[next]
            if Self.isBlank(line) {
                // Blank lines belong to the text only if more of it follows.
                guard let following = lines[next...].first(where: { !Self.isBlank($0) }),
                      Self.indent(of: following) > keyIndent else { break }
                folder.addBlankLine()
            } else if Self.indent(of: line) > keyIndent {
                folder.add(Self.withoutComment(Self.trimmed(line)))
            } else {
                break
            }
            next += 1
        }
        return folder.text
    }

    /// Reads up to the closing quote, which may be several lines further on.
    private mutating func quoted(_ start: Substring, quote: Character) throws(LyricsfileError) -> String {
        let firstLine = next - 1
        var rest = start
        var text = ""
        var pendingBreaks = 0
        var joinsNextLine = false

        func flushBreaks() {
            guard pendingBreaks > 0 else { return }
            if pendingBreaks > 1 {
                text += String(repeating: "\n", count: pendingBreaks - 1)
            } else if !joinsNextLine {
                text += " "
            }
            pendingBreaks = 0
            joinsNextLine = false
        }

        while true {
            // Spaces at the end of a line vanish when the text continues, so hold them back.
            var heldSpaces = ""
            while let character = rest.popFirst() {
                if character == quote {
                    if quote == "'", rest.first == "'" {
                        rest.removeFirst()
                    } else {
                        flushBreaks()
                        text += heldSpaces
                        let after = Self.trimmed(rest)
                        guard after.isEmpty || after.hasPrefix("#") else { throw unrecognised(at: next - 1) }
                        return text
                    }
                } else if character == " " {
                    heldSpaces.append(character)
                    continue
                }
                flushBreaks()
                text += heldSpaces
                heldSpaces = ""
                if quote == "\"", character == "\\" {
                    if rest.isEmpty {
                        joinsNextLine = true
                    } else {
                        text.unicodeScalars.append(try escape(&rest))
                    }
                } else {
                    text.append(character)
                }
            }
            guard next < lines.count else { throw .unrecognised(line: firstLine + 1) }
            rest = Self.trimmed(lines[next])
            next += 1
            pendingBreaks += 1
        }
    }

    private func escape(_ rest: inout Substring) throws(LyricsfileError) -> Unicode.Scalar {
        let simple: [Character: Unicode.Scalar] = [
            "0": "\0", "a": "\u{07}", "b": "\u{08}", "t": "\t", "n": "\n", "v": "\u{0B}", "f": "\u{0C}",
            "r": "\r", "e": "\u{1B}", " ": " ", "\"": "\"", "/": "/", "\\": "\\",
            "N": "\u{85}", "_": "\u{A0}", "L": "\u{2028}", "P": "\u{2029}",
        ]
        let digits: [Character: Int] = ["x": 2, "u": 4, "U": 8]
        let code = rest.removeFirst()
        if let scalar = simple[code] { return scalar }
        if let count = digits[code], rest.count >= count,
           let number = UInt32(rest.prefix(count), radix: 16), let scalar = Unicode.Scalar(number) {
            rest.removeFirst(count)
            return scalar
        }
        throw unrecognised(at: next - 1)
    }

    nonisolated(unsafe) private static let blockHeader = /([|>])([1-9])?([+-])?([1-9])?/

    /// Text introduced by "|" (keep the lines) or ">" (fold them).
    private mutating func blockText(header: Substring, keyIndent: Int) throws(LyricsfileError) -> String {
        guard let match = header.wholeMatch(of: Self.blockHeader) else {
            throw unrecognised(at: next - 1)
        }
        var body: [Substring] = []
        while next < lines.count, Self.isBlank(lines[next]) || Self.indent(of: lines[next]) > keyIndent {
            body.append(lines[next])
            next += 1
        }
        let explicit = (match.2 ?? match.4).flatMap { Int($0) }.map { keyIndent + $0 }
        let indent = explicit ?? body.first { !Self.isBlank($0) }.map(Self.indent) ?? 0
        let content = body.map { $0.dropFirst(min(indent, Self.indent(of: $0))) }

        var text: String
        if match.1 == "|" {
            text = content.joined(separator: "\n")
        } else {
            var folder = LineFolder(first: content.first ?? "")
            for line in content.dropFirst() {
                if line.isEmpty { folder.addBlankLine() } else { folder.add(line) }
            }
            text = folder.text
        }
        while text.last == "\n" { text.removeLast() }
        return match.3 == "-" || text.isEmpty ? text : text + "\n"
    }

    // MARK: Lines

    private mutating func peek() -> Substring? {
        skipBlankLines()
        return next < lines.count ? lines[next] : nil
    }

    private mutating func skipBlankLines() {
        while next < lines.count, Self.isBlank(lines[next]) || Self.trimmed(lines[next]).hasPrefix("#") {
            next += 1
        }
    }

    /// Names only the line number, because the line itself may be a lyric and errors get logged.
    private func unrecognised(at index: Int? = nil) -> LyricsfileError {
        .unrecognised(line: (index ?? next) + 1)
    }

    // A song with a time for every word has thousands of lines, so these look at bytes where that is enough. Regular
    // expressions took more than thirty times as long.

    /// Letters, digits and underscores, then a colon at the end of the line or before a space.
    private static func keyAndValue(_ line: Substring) -> (key: String, value: Substring)? {
        guard let colon = line.utf8.firstIndex(where: { !isKeyByte($0) }), line.utf8[colon] == UInt8(ascii: ":"),
              let first = line.utf8.first, colon > line.startIndex, !(UInt8(ascii: "0")...UInt8(ascii: "9")).contains(first) else { return nil }
        let value = line[line.utf8.index(after: colon)...]
        guard value.first?.isWhitespace ?? true else { return nil }
        return (String(line[..<colon]), value)
    }

    private static func isKeyByte(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
             UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"): true
        default: false
        }
    }

    /// Printable ASCII, and not a space.
    private static func isVisible(_ byte: UInt8?) -> Bool {
        byte.map { (0x21...0x7E).contains($0) } ?? false
    }

    private static func indent(of line: Substring) -> Int {
        line.utf8.prefix { $0 == UInt8(ascii: " ") }.count
    }

    private static func isBlank(_ line: Substring) -> Bool {
        if isVisible(line.utf8.first(where: { $0 != UInt8(ascii: " ") })) { return false }
        return line.allSatisfy(\.isWhitespace)
    }

    private static func trimmed(_ line: Substring) -> Substring {
        if isVisible(line.utf8.first), isVisible(line.utf8.last) { return line }
        var line = line.drop { $0.isWhitespace }
        while line.last?.isWhitespace == true { line.removeLast() }
        return line
    }

    private static func withoutComment(_ line: Substring) -> Substring {
        guard let comment = line.firstRange(of: " #") else { return line }
        return trimmed(line[..<comment.lowerBound])
    }
}

/// Joins lines the way YAML does: one line break becomes a space, and each blank line becomes a line break.
private struct LineFolder {
    private(set) var text: String
    private var blankLines = 0

    init(first: Substring) {
        text = String(first)
    }

    mutating func addBlankLine() {
        blankLines += 1
    }

    mutating func add(_ line: Substring) {
        text += blankLines > 0 ? String(repeating: "\n", count: blankLines) : " "
        text += line
        blankLines = 0
    }
}
