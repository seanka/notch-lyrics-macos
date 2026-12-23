import AppKit
import LyricsCore

/// Measures and draws one line of text. Both use the same layout, so what fits when measured fits when drawn.
nonisolated enum LineText {
    static func font(size: CGFloat) -> NSFont { .systemFont(ofSize: size, weight: .semibold) }

    static func width(_ text: String, size: CGFloat) -> CGFloat {
        CTLineGetTypographicBounds(line(text, size: size), nil, nil, nil)
    }

    /// Free space on both sides of the image.
    private static let padding: CGFloat = 2

    /// White on transparent, with room above and below for scripts taller than Latin.
    static func image(_ text: String, size: CGFloat, height: CGFloat, scale: CGFloat) -> CGImage? {
        image(line(text, size: size), font: font(size: size), height: height, scale: scale)
    }

    /// The same for a small line in several brightnesses. Room for tall scripts, too.
    static func image(_ text: NSAttributedString, scale: CGFloat) -> CGImage? {
        guard text.length > 0, let font = text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont else { return nil }
        // An even number, so that the middle lies between two rows of pixels at every size.
        return image(CTLineCreateWithAttributedString(text), font: font, height: 2 * (font.pointSize * 1.2).rounded(.up), scale: scale)
    }

    private static func image(_ line: CTLine, font: NSFont, height: CGFloat, scale: CGFloat) -> CGImage? {
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        let bounds = CGSize(width: (width + 2 * padding).rounded(.up), height: height)
        guard let context = CGContext(
            data: nil, width: Int(bounds.width * scale), height: Int(bounds.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.scaleBy(x: scale, y: scale)
        // The baseline follows the main typeface, so lines with other scripts do not jump up or down.
        context.textPosition = CGPoint(x: padding, y: (height - font.ascender - font.descender) / 2)
        CTLineDraw(line, context)
        return context.makeImage()
    }

    /// A stretch of the image that belongs to one word.
    struct Stretch: Equatable {
        /// Counted in the order of singing.
        var word: Int
        var left: CGFloat
        var right: CGFloat
    }

    /// Where the words are in the image, from left to right and without gaps. Taken from the line as it is drawn, so
    /// kerning and every script are right. A word can have two stretches where the direction of writing changes.
    static func stretches(of words: [SungWord], in text: String, size: CGFloat) -> [Stretch] {
        var found: [Stretch] = []
        for run in CTLineGetGlyphRuns(line(text, size: size)) as! [CTRun] {
            let count = CTRunGetGlyphCount(run), all = CFRange(location: 0, length: 0)
            var indices = [CFIndex](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            var advances = [CGSize](repeating: .zero, count: count)
            CTRunGetStringIndices(run, all, &indices)
            CTRunGetPositions(run, all, &positions)
            CTRunGetAdvances(run, all, &advances)
            var last: Int?
            for glyph in 0..<count {
                // Only spaces belong to no word.
                guard let word = words.firstIndex(where: { $0.place.contains(indices[glyph]) }) else { continue }
                let left = positions[glyph].x + padding, right = left + advances[glyph].width
                if let last, found[last].word == word {
                    found[last].left = min(found[last].left, left)
                    found[last].right = max(found[last].right, right)
                } else {
                    last = found.count
                    found.append(Stretch(word: word, left: left, right: right))
                }
            }
        }
        found.sort { $0.left < $1.left }
        // They meet in the middle of the space between them.
        for index in found.indices.dropFirst() {
            let middle = (found[index - 1].right + found[index].left) / 2
            (found[index - 1].right, found[index].left) = (middle, middle)
        }
        return found
    }

    private static func line(_ text: String, size: CGFloat) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: font(size: size), .foregroundColor: NSColor.white,
        ]))
    }
}
