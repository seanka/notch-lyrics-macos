import AppKit

/// Measures and draws one line of text. Both use the same layout, so what fits when measured fits when drawn.
nonisolated enum LineText {
    static func font(size: CGFloat) -> NSFont { .systemFont(ofSize: size, weight: .semibold) }

    static func width(_ text: String, size: CGFloat) -> CGFloat {
        CTLineGetTypographicBounds(line(text, size: size), nil, nil, nil)
    }

    /// White on transparent, with room above and below for scripts taller than Latin.
    static func image(_ text: String, size: CGFloat, height: CGFloat, scale: CGFloat) -> CGImage? {
        let line = line(text, size: size)
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        let bounds = CGSize(width: (width + 4).rounded(.up), height: height)
        guard let context = CGContext(
            data: nil, width: Int(bounds.width * scale), height: Int(bounds.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.scaleBy(x: scale, y: scale)
        // The baseline follows the main typeface, so lines with other scripts do not jump up or down.
        let font = font(size: size)
        context.textPosition = CGPoint(x: 2, y: (height - font.ascender - font.descender) / 2)
        CTLineDraw(line, context)
        return context.makeImage()
    }

    private static func line(_ text: String, size: CGFloat) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: font(size: size), .foregroundColor: NSColor.white,
        ]))
    }
}
